# Flutter web under a subpath

Start for a locally created, trustworthy build with suitable base-href.

```sh
dart run packages/factory_cli/bin/factory.dart web-rehearsal ../app/build/web --base /demo/
```

The server outputs the loopback address. Open a detailed route and reload the page. HTML navigation without file extension gets the app shell. Missing static files remain 404. The listener checks the original path before URI normalization and serves one request per connection. A matching ETag returns HTTP 304 with an empty body. Ctrl+C closes the listener.

For automated testing, WebVersions.activate takes the expected SHA-256 manifest as second parameter. The last working version remains active with different bytes. WebVersions.rollback restores the previous snapshot in the running process. No productive delivery.
