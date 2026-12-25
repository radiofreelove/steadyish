A guide gets made on GitHub's computers, signed, and put on a web server as one file. Your phone downloads it, checks the signature and shows it. That is the whole system.

## Three times a week

| Day | What happens |
| --- | --- |
| Monday | A robot reads the pages of all 24 programs and changes the status of a card if a page has changed. It also asks whether a cited study was retracted. |
| Tuesday and Friday | It reads five public feeds with studies and policy news. A model drafts up to two cards, and most stories never get that far. |

After each run the engine builds a new guide, signs it, and replaces the old one. The website gets rebuilt from the same file.

## Between the source and your screen

1. Ordinary code throws out press releases, supplements, animal studies and everything too old.
2. A model from Google sorts the rest and drafts a card.
3. [56 rules](Rules-explained.md) look at every sentence.
4. Two models from other companies compare the draft with its source. Both have to say yes.
5. The guide is signed with a key that exists only on GitHub.
6. The app checks the signature before it reads the first word, and the hash of a recording before it plays the first second.

A card that fails a step stays out of the guide. If the signing or the upload fails, the last good guide stays where it is.

## What the parts are called

| Name | What it is |
| --- | --- |
| Edition | The signed file with everything in it |
| Weekly Drop | Up to four cards about new studies or money, each on show for seven days |
| Pocket Stone | The stone on the screen that paces a breath under your thumb |
| Watchdog | The Monday robot |

[Architecture](https://github.com/radiofreelove/steadyish/blob/main/docs/architecture.md) has the drawing and the details.
