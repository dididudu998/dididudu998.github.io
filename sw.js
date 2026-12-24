// Network-first for HTML navigation: GitHub Pages sets Cache-Control: max-age=600,
// which can leave browsers holding an old HTML that references deleted hashed assets.
// Static assets (hashed, immutable) still use the browser cache normally.
self.addEventListener('fetch', function (event) {
	const req = event.request;
	if (req.method !== 'GET') return;

	const accept = req.headers.get('accept') || '';
	const isNavigation = req.mode === 'navigate' || accept.includes('text/html');

	if (isNavigation) {
		event.respondWith(
			fetch(req, { cache: 'no-store' }).catch(function () {
				return caches.match(req);
			})
		);
	}
});
