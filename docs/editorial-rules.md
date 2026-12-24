# Editorial rules

A model writes the weekly cards. These 56 rules decide whether anybody sees them. They are ordinary code in `packages/steadyish_core/lib/src/rules/`, they never call a model, and each one has a test that passes and a test that fails.

The same rules check the programs, resets and texts that ship with the app, and the documentation you are reading.

## Before drafting and source integrity

These run on every story before a model sees any of it. Rule 12 also runs every week on the studies that resets and cards already cite.

| Rule | Name in the code | What it does |
| --- | --- | --- |
| 1 | `prefilterErratumOrCorrection` | Skips errata, corrections and retraction notices. |
| 2 | `prefilterPressRelease` | Skips press releases and newswire copy. |
| 3 | `prefilterSupplementOrAlternativeCure` | Skips supplements and alternative cures. |
| 4 | `prefilterCommercialLeadGenOrAffiliate` | Skips affiliate links, sponsored posts and sales pitches. |
| 5 | `prefilterEpidemiologyScare` | Skips incidence and mortality statistics that offer caregivers nothing to do. |
| 6 | `prefilterAnimalOrCellLineOnly` | Skips studies done only in animals or cells. |
| 7 | `prefilterPaywallTeaser` | Skips pages that show a teaser instead of the text. |
| 8 | `freshnessStale` | Skips studies older than 45 days, reviews older than 90 and policy news older than 30. |
| 9 | `freshnessFutureDate` | Skips items dated in the future. |
| 10 | `dedupeUrlSeen` | Skips links seen before. |
| 11 | `dedupeStudySeen` | Skips studies seen before under another link. |
| 12 | `integrityRetractedOrClosed` | Skips retracted papers and programs that are closed. |

## Structure, readability and limits

These run on cards, programs and resets. Rule 22 runs in the app.

| Rule | Name in the code | What it does |
| --- | --- | --- |
| 13 | `requiredField` | Every field must have something in it. |
| 14 | `urlHttpsOnly` | Every link must be plain https. |
| 15 | `urlMatchesSource` | A card must link to the exact page it was written from. |
| 16 | `dropWordLimit` | Weekly Drop cards stay short enough to read in 90 seconds. |
| 17 | `lifelineWordLimit` | Lifeline cards stay short. |
| 18 | `resetScriptWordLimit` | Spoken resets run 120 to 450 words. |
| 19 | `takeawayCount` | Each card has two or three takeaways. |
| 20 | `readabilityCeiling` | Body text stays at or below a ninth-grade reading level. |
| 21 | `mandatoryCatchPresent` | Every program and card must state a real limit. |
| 22 | `triageCapExceeded` | The daily card holds two urgent items, one handoff and one thing to drop. |

## Tone, safety and house style

These run on every sentence a reader can see, whoever wrote it. You can try them with `dart run steadyish_engine check-sentence "Your sentence here."`

| Rule | Name in the code | What it does |
| --- | --- | --- |
| 23 | `wooMiracleOrCure` | No miracle cures. |
| 24 | `wooManifestOrEnergy` | No manifesting, energy fields, toxins or alkaline diets. |
| 25 | `toxicPositivityReason` | No telling people that this happened for a reason. |
| 26 | `toxicHeroWarrior` | No heroes, warriors or battles. |
| 27 | `patronizingSelfCareCliche` | No bubble baths or oxygen masks. |
| 28 | `geriatricFramingMismatch` | No advice that assumes everyone involved is over 65. |
| 29 | `unsolicitedMedicalAdvice` | No instructions about medicine or treatment. |
| 30 | `therapyOrDiagnosisClaim` | No claims to treat, diagnose or replace therapy. |
| 31 | `crisisBypassUnsafe` | Any mention of suicide or crisis must carry 988. |
| 32 | `hypeBreakthrough` | No breakthroughs, except clinical terms such as breakthrough pain. |
| 33 | `hypeGameChanger` | No game changers. |
| 34 | `hypeRevolutionary` | Nothing is revolutionary. |
| 35 | `formExclamationMark` | No exclamation marks. |
| 36 | `formLongDash` | No en dashes or em dashes. |
| 37 | `formCurlyQuote` | Straight quotes only. |
| 38 | `formPlaceholder` | No leftover brackets, braces or to-do notes. |
| 39 | `formEmojiBanned` | No emoji. |
| 40 | `formStreakOrGuiltCopy` | No streaks, badges or guilt. |

## Facts, numbers, eligibility and quotes

These compare a card with the text it was written from. Rules 42 and 47 also look at the field guide.

| Rule | Name in the code | What it does |
| --- | --- | --- |
| 41 | `numberNotInSource` | Every number must appear in the source. |
| 42 | `eligibilityOverclaim` | Nothing is free for everyone when the source sets limits. |
| 43 | `absoluteMeasureMissing` | A percent change needs the actual before and after numbers. |
| 44 | `endpointMismatch` | A card may only claim outcomes the source measured. |
| 45 | `studyPopulationHonesty` | A study that did not enroll caregivers must say so. |
| 46 | `verbatimQuoteUnmatched` | Quoted words must appear in the source, word for word. |
| 47 | `liveStatusContradiction` | A program cannot be marked open while its page says closed. |
| 48 | `spendOrPrivacyContractViolated` | Every model call opts out of storage, hides its key and caps its output. |
| 49 | `audioSpecInvalid` | Clips stay under 1.5 MB and 260 seconds and always have a transcript. |

## Haptics, safety, audit agreement and assembly

These run while an edition is put together. One failure and nothing gets signed.

| Rule | Name in the code | What it does |
| --- | --- | --- |
| 50 | `hapticPatternOutOfBounds` | Haptic patterns stay slow and gentle. |
| 51 | `auditorConsensusFailed` | Two independent models from two other vendors must both approve. |
| 52 | `weeklyDropCap` | Four cards a week at most. |
| 53 | `duplicateIdOrRetiredConflict` | No repeated identifiers, and nothing retired comes back. |
| 54 | `crisisHelplinesMissing` | 988 and the Cancer Support Helpline are always listed. |
| 55 | `dedicationAndCompanionParity` | The dedication and the Chairside line stay word for word. |
| 56 | `scriptPlaceholderSafety` | Boundary texts may only use the Name, Partner and Day tokens. |

## The limits behind the rules

| Where | Limit |
| --- | --- |
| Age of a study, a review, or news about a law or a fund | 45, 90 and 30 days |
| Shortest source text worth using | 200 characters |
| Card: badge, headline, main text | 8, 18 and 65 words |
| Card: a takeaway's label and text, the skeptic note | 4, 22 and 35 words |
| Program: tagline, description, who qualifies, the catch | 14, 55, 45 and 40 words |
| Spoken reset | 120 to 450 words |
| Reading level of body text | Grade 9 on the Flesch-Kincaid scale. Names of programs and publishers do not count. |

## Exceptions on purpose

Rules 23 to 30, 32 to 34 and 40 are switched off for the texts in Shield. A text that turns down a miracle cure has to be able to say what it is turning down. The rules about crisis language and typing stay on.

Four rules look at the words around a match before they object:

- Rule 27 lets an oxygen mask through when the sentence is about a hospital or a plane.
- Rule 28 lets a word like Medicare through when the sentence says who it is for.
- Rule 30 lets a sentence through when it says that something does not treat or replace therapy.
- Rule 31 lets words about suicide through when 988 stands in the same text.

The documentation, the wiki included, is excused from rules 28 to 31 and 40, because it has to describe what they forbid.

## What a card about a study has to admit

Rule 45 looks for caregivers, partners or couples in the source. If the study enrolled someone else, the card has to say so. Rule 43 asks for real numbers next to every percentage, because "half as many" can mean two people fewer. Rule 44 refuses an outcome that the study never measured, such as better sleep in a study that asked only about mood.

## What a program has to admit

`the_catch` is a required field, and rule 21 refuses `none` and `no catch` as answers. A program is open only when its own page says it is taking people. If we cannot tell, the label says Verify on Site. [Lifelines and the watchdog](lifelines-and-watchdog.md) has the details.

## When a rule gets it wrong

Rules miss things and sometimes object to a good sentence. [Tell us which](https://github.com/radiofreelove/steadyish/issues/new?template=tone_or_woo_flag.yml). A fix starts with that sentence as a failing test. Changing a rule to let one card through is not a reason we accept.
