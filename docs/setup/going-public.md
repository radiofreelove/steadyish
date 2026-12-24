# Going public checklist

The repository has been public from its first commit. The app and the website become public in two steps, and each has its own list.

## Before the website

- [ ] The pull request is merged with every check green
- [ ] `https://readsteadyish.com` opens, and `http://` leads to `https://`
- [ ] Every page answers with the security headers. The deploy checks that and turns red if one is missing.
- [ ] Search engines are asked to stay away from the preview address and from nowhere else
- [ ] `https://readsteadyish.com/.well-known/security.txt` names the right mailbox
- [ ] A test message to each of the three mailboxes arrives
- [ ] Somebody other than the author has read the home page, the support page and the privacy page

## Before the first cards go out

- [ ] The service test passed for all six services
- [ ] All 24 programs were compared with their own pages by a person
- [ ] All 12 recordings were heard to the end
- [ ] 15 trial cards passed [the six questions](../roadmap.md#the-six-questions-of-the-trial-run)
- [ ] The score is on the methodology page and in the wiki
- [ ] The script in [Verify an edition](../verify-an-edition.md) works on the live files
- [ ] `spend-report` agrees with Google AI Studio

Then the owner sets `AUTOPUBLISH_ENABLED` to `true`.

## Before the App Store

- [ ] A person walked through the app on a real iPhone and a real iPad
- [ ] The texts in [`config/app_store_listing.json`](../../config/app_store_listing.json) are true for this version
- [ ] The screenshots come from the same build
- [ ] The support page answers the questions that a new reader will have

## What is public for good

Think about these before the first post, the first mention or the first link:

- The commit history, with every name and time in it
- The owner's name in the license and in the store, where Apple shows the name of the account's holder
- Every issue and every answer. Personal and health information does not belong there, and each form says so.
- The dedication. It was chosen to say little.

## The first week

- Read `editorial@` every day.
- Look at the Tuesday and Friday runs, and at Monday's.
- Expect one program to be labelled wrong. Fix it with the override and write it down on the corrections page. That page is allowed to have entries.
