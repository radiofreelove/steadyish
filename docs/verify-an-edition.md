# Verify an edition

Two promises are worth checking for yourself: that the guide you read was signed by us and not changed on the way, and that a recording is the one the guide names. You need `curl`, `jq`, `base64`, `sha256sum` and OpenSSL 3.

```bash
set -eu

# 1. The live guide, and the public keys from this repository.
curl -sSfo latest.json https://readsteadyish.com/edition/v1/latest.json
curl -sSfo edition_keys.json https://raw.githubusercontent.com/radiofreelove/steadyish/main/config/edition_keys.json

# 2. Take the envelope apart.
KEY_ID=$(jq -r .key_id latest.json)
KEY=$(jq -er --arg id "$KEY_ID" '.keys[$id]' edition_keys.json)
jq -r .payload latest.json | base64 -d > payload.json
jq -r .signature latest.json | base64 -d > signature.bin

# 3. Wrap the 32 raw key bytes the way OpenSSL expects them.
{ printf '\060\052\060\005\006\003\053\145\160\003\041\000'; printf '%s' "$KEY" | base64 -d; } > key.der
openssl pkey -pubin -inform DER -in key.der -out key.pem

# 4. Check the signature over the exact payload bytes.
openssl pkeyutl -verify -pubin -inkey key.pem -rawin -in payload.json -sigfile signature.bin

# 5. Check one recording, if the guide has any yet.
CLIP=$(jq -c 'first(.resets[].audio | select(. != null)) // empty' payload.json)
if [ -n "$CLIP" ]; then
  curl -sSfo clip.m4a "$(printf '%s' "$CLIP" | jq -r .url)"
  printf '%s  clip.m4a\n' "$(printf '%s' "$CLIP" | jq -r .sha256)" | sha256sum -c -
else
  echo "No recordings in this edition."
fi
```

Step 4 prints `Signature Verified Successfully`, and step 5 prints `clip.m4a: OK`. After that `payload.json` is the guide in plain JSON, so `jq '.lifelines[] | {name, live_status, the_catch}' payload.json` lists every program with its catch.

The OpenSSL that comes with macOS is a different program called LibreSSL. Install the real one with `brew install openssl@3 jq`, use the `openssl` in `$(brew --prefix openssl@3)/bin`, and replace `sha256sum` with `shasum -a 256` if your Mac does not have it.

## What a good signature proves

It proves that somebody holding our private key signed these exact bytes. The key sits in a GitHub environment that only workflows on `main` can read.

It says nothing about whether a program will accept you or whether a study is any good. For that, every card links to its source.

## If it fails

Try again after five minutes, which is how long the guide may stay in a cache. If it still fails, please write to [security@readsteadyish.com](mailto:security@readsteadyish.com) and attach `latest.json`. The file holds nothing personal.

The app does the same check on every download and again each time it opens its saved copy. [Edition format](edition-format.md#the-order-of-checks) lists the steps.
