You do not have to trust our web server. Every guide carries a signature, and the public key is in the repository.

[The full script](https://github.com/radiofreelove/steadyish/blob/main/docs/verify-an-edition.md) takes a minute to run in a terminal. It downloads the live guide, checks the signature with OpenSSL, and compares a recording with the hash in the guide. Our tests run the same script against good and damaged files.

## What a good signature tells you

- The guide was made by somebody with our private key.
- Nobody changed a letter of it since then.
- Every recording that matches its hash is the one we meant.

## What it does not tell you

That we were right. A signed guide can hold a mistake, and [a person has to find it](Autonomous-verification.md).

## What the app does with it

The app makes the same check every time it reads the guide, including the copy it keeps for offline use. It also refuses a guide that is older than the one it has. If a check fails, it keeps the last good guide and says so.
