# Signed transfer locally bundled

A trusted person signs the exact bytes of the UTF-8-Manifesto with Ed25519. The separate signature file contains 64 Binary bytes. The public key must come from an independently confirmed source. The local keychain is a JSON assignment of identifier to 32 public bytes as 64 Hex marker. Private keys do not belong in the project or in the archive.

Example structure with placeholders

```json
{
  "commit": "<40 Hex marker>",
  "signer": "qa",
  "expires": "2027-01-31",
  "instructions": "Install on the isolated test profile",
  "files": [
    {"path":"images/start.png","sha256":"<64 Hex marker>","store":"play","locale":"en-US"}
  ]
}
```

```bash
python -m scripts.extensions.lab.delivery ./files manifest.json manifest.sig trusted.json qa "$(git rev-parse HEAD)" ./handoff.zip
```

Needs Python 3.11, OpenSSL 3 and a destination directory with hardlink support. The output contains the manifest, signature and checked files per store and language. A false signature, deviating files, name collisions, expired releases or an existing destination prevent the transfer. The expiry date applies including the mentioned local day. There is no upload.
