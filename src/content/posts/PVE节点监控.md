---
title: "PVE节点监控"
published: 2026-12-24
draft: false
category: "tech"
tags: ["PVE", "监控", "虚拟化"]
---

# 高可用

PVE没有VMware那样的DRS，动态的资源调用，用于平衡各个节点之间的资源。比如有的节点CPU/内存已经耗费很大了，VMware会自动迁移虚拟机到空闲节点。但是PVE本身没有这个功能。

这个工具有。但是我没有使用，因为目前这个PVE是测试环境，数据量也很少，不到10TB。就用监控，提前知道个大概就可以了。

https://github.com/credativ/ProxLB



# PVE监控配置过程

在PVE的数据中心选择通知，添加smtp服务，并测试发给自己可以收到。

通过后就可以用下面的脚本，创建一个/usr/local/bin/pve_resource_alert.sh文件。

然后在crontab里面创建一个每隔5分钟检查的定时任务：*/5 * * * * /usr/local/bin/pve_resource_alert.sh

就可以了。


```python
#!/usr/bin/env python3
import os
import time
import json
import smtplib
import subprocess
from email.message import EmailMessage

# ================= Configuration =================
THRESHOLD = 75           # Alert threshold (%), set to 1 temporarily for testing
TARGET_SMTP = "smtp"     # Your SMTP target name in PVE Notifications
COOLDOWN = 3600          # Cooldown in seconds per node (3600s = 1 hour)
STATE_DIR = "/tmp/pve_alert_state"
# =================================================

os.environ["LC_ALL"] = "C.UTF-8"
os.makedirs(STATE_DIR, exist_ok=True)

def get_user_email(userid):
    user_cfg = "/etc/pve/user.cfg"
    if os.path.exists(user_cfg):
        with open(user_cfg, "r") as f:
            for line in f:
                # Format: user:root@pam:1:0::::email@example.com:::
                if line.startswith(f"user:{userid}:"):
                    parts = line.split(":")
                    if len(parts) > 7 and parts[6]:
                        return parts[6].strip()
    return None

def load_pve_smtp_config(target_name):
    conf = {}
    current_sec = None
    files = ["/etc/pve/notifications.cfg", "/etc/pve/priv/notifications.cfg"]
    for f in files:
        if not os.path.exists(f):
            continue
        with open(f, "r") as fp:
            for line in fp:
                if not line.strip() or line.strip().startswith("#"):
                    continue
                if not line.startswith((" ", "\t")) and ":" in line:
                    sec_type, sec_name = line.strip().split(":", 1)
                    current_sec = f"{sec_type.strip()}:{sec_name.strip()}"
                    conf.setdefault(current_sec, {})
                elif current_sec and line.startswith((" ", "\t")):
                    parts = line.strip().split(None, 1)
                    if len(parts) == 2:
                        conf[current_sec][parts[0]] = parts[1]

    target_key = f"smtp:{target_name}"
    if target_key not in conf:
        raise ValueError(f"SMTP target '{target_name}' not found in /etc/pve/notifications.cfg")
    return conf[target_key]

def send_via_pve_smtp(smtp_conf, subject, body):
    msg = EmailMessage()
    msg["Subject"] = subject
    from_addr = smtp_conf.get("from-address")
    msg["From"] = from_addr

    # Resolve recipient from mailto or mailto-user (e.g. root@pam)
    to_addr = smtp_conf.get("mailto")
    if not to_addr and smtp_conf.get("mailto-user"):
        to_addr = get_user_email(smtp_conf.get("mailto-user"))
    if not to_addr:
        to_addr = from_addr
    msg["To"] = to_addr

    msg.set_content(body)

    server_host = smtp_conf.get("server")
    mode = smtp_conf.get("mode", "starttls").lower()
    default_port = 465 if mode == "tls" else (25 if mode == "insecure" else 587)
    port = int(smtp_conf.get("port", default_port))
    username = smtp_conf.get("username")
    password = smtp_conf.get("password")

    if mode == "tls":
        server = smtplib.SMTP_SSL(server_host, port, timeout=15)
    else:
        server = smtplib.SMTP(server_host, port, timeout=15)
        if mode == "starttls":
            server.starttls()

    if username and password:
        server.login(username, password)
    server.send_message(msg)
    server.quit()
    return to_addr

def main():
    raw = subprocess.check_output(["pvesh", "get", "/nodes", "--output-format", "json"])
    nodes = json.loads(raw)
    smtp_conf = load_pve_smtp_config(TARGET_SMTP)

    for node in nodes:
        if node.get("status") != "online":
            continue
        name = node["node"]
        cpu_pct = round(node.get("cpu", 0) * 100, 1)
        mem_pct = round((node.get("mem", 0) / node.get("maxmem", 1)) * 100, 1)

        alerts = []
        if cpu_pct > THRESHOLD:
            alerts.append(f"- High CPU Usage: {cpu_pct}% (Threshold: {THRESHOLD}%)")
        if mem_pct > THRESHOLD:
            alerts.append(f"- High Memory Usage: {mem_pct}% (Threshold: {THRESHOLD}%)")

        if alerts:
            lock_file = os.path.join(STATE_DIR, f"{name}.lock")
            now = int(time.time())
            last_alert = 0
            if os.path.exists(lock_file):
                with open(lock_file, "r") as f:
                    last_alert = int(f.read().strip() or 0)

            if (now - last_alert) >= COOLDOWN:
                subject = f"[PVE Cluster Alert] Node {name} Resource Usage > {THRESHOLD}%"
                body = (
                    f"Alert Time: {time.strftime('%Y-%m-%d %H:%M:%S')}\n"
                    f"Target Node: {name}\n\n"
                    f"Details:\n" + "\n".join(alerts) + "\n\n"
                    f"Action Recommended: Check running VMs on {name} and consider live-migrating workloads."
                )
                recipient = send_via_pve_smtp(smtp_conf, subject, body)
                with open(lock_file, "w") as f:
                    f.write(str(now))
                print(f"[{name}] Alert email sent successfully to {recipient} via '{TARGET_SMTP}'.")

if __name__ == "__main__":
    main()
```

# 测试

将Threshold设置为1.

收到的邮件效果如下：

Alert Time: 2026-12-24 10:36:56
Target Node: pve004

Details:
- High Memory Usage: 5.9% (Threshold: 1%)

Action Recommended: Check running VMs on pve004 and consider live-migrating workloads.