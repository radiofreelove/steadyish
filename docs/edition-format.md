# Edition format

The whole field guide travels as one signed JSON file at [readsteadyish.com/edition/v1/latest.json](https://readsteadyish.com/edition/v1/latest.json). The app, the website and anyone with `curl` read the same bytes. A copy signed the same way ships inside the app, so the first launch needs no connection.

`packages/steadyish_core` defines the format, and `dart run steadyish_engine codegen` writes the Swift types from it. The files in `test_vectors/` hold good and damaged editions that the Dart and the Swift tests both have to judge the same way.

## The envelope

```json
{
  "format": "steadyish.signed-edition",
  "version": 1,
  "key_id": "2027-01",
  "payload": "eyJmb3JtYXQiOiJzdGVhZHlpc2guZWRpdGlvbiIs...",
  "signature": "q3J0b2Zz..."
}
```

| Field | Meaning |
| --- | --- |
| `format`, `version` | Fixed. Anything else is refused. |
| `key_id` | Which public key in [`config/edition_keys.json`](../config/edition_keys.json) to use |
| `payload` | The edition as compact UTF-8 JSON, in standard base64 with padding, at most 524,288 bytes once decoded |
| `signature` | The 64-byte Ed25519 signature over exactly those decoded bytes, in standard base64 |

Signing the bytes means nobody has to agree on how to sort or space JSON.

## The order of checks

A reader works through five steps and stops at the first one that fails. It reads nothing inside the payload until the signature has passed.

| Step | Question | Name of the failure |
| --- | --- | --- |
| 1 | Is this an envelope, with valid base64 and sane sizes? | `malformed_envelope` |
| 2 | Do we trust the key it names? | `unknown_key` |
| 3 | Does the signature match the payload bytes? | `bad_signature` |
| 4 | Does the payload follow every rule below? | `malformed_payload` |
| 5 | Is it newer than the last edition shown, and not dated more than 48 hours ahead? | `stale`, `from_the_future` |

Step 5 stops somebody from serving an old, correctly signed guide in which a closed program still looks open. The same edition twice is fine. Another edition with the same time is not. When a check fails, the app keeps the guide it already had and says so.

## The payload

| Field | Holds |
| --- | --- |
| `format`, `version` | `steadyish.edition` and `1` |
| `edition_date` | The day, as `YYYY-MM-DD` |
| `published_at` | When it was signed, as `YYYY-MM-DDTHH:MM:SSZ` |
| `weekly_drop` | 0 to 4 cards |
| `lifelines` | 1 to 200 programs |
| `resets` | 1 to 100 resets |
| `shield_scripts` | 1 to 200 texts |
| `still_us_prompts` | 1 to 200 questions |
| `crisis_helplines` | 1 to 10 numbers, and 988 has to be one of them |
| `retired_ids` | Items that came down for good. None of them may still be listed. |

These hold everywhere:

- An `id` uses lower-case letters, digits and single hyphens. It appears once in its list and never changes.
- Text is never blank.
- Links use https, name a real host, and carry no login or unusual port.
- Lengths, counts and times are whole numbers.

### Weekly cards

| Field | Rule |
| --- | --- |
| `kind` | `grant_alert`, `rights_or_policy` or `caregiver_study` |
| `badge`, `headline`, `why_this_helps_at_40`, `skeptic_note` | Text |
| `key_takeaways` | 2 or 3 objects with a `label` and a `text` |
| `primary_source` | `title`, `publisher`, `url` and `published_on` |
| `audit` | `rules_passed`, `drafter_model` and 2 to 4 `auditor_models` |

### Programs

| Field | Rule |
| --- | --- |
| `name`, `tagline`, `what_it_actually_is`, `who_really_qualifies`, `the_catch` | Text. A program without a catch is refused. |
| `category` | `money_and_bills`, `house_and_meals`, `work_and_legal`, `travel_and_flights`, `resets_and_retreats`, `peer_low_pressure` or `kids_at_home` |
| `kids_only` | True for programs that need a child at home. The app hides them until the reader asks. |
| `apply_minutes` | Our estimate, 1 to 600 |
| `url` | The page where people apply |
| `live_status` | `open`, `waitlist_or_seasonal`, `paused` or `verify_on_site` |
| `status_note`, `last_checked_at` | What the last look found, and when |

### Resets

| Field | Rule |
| --- | --- |
| `situation` | Lower-case words with underscores, such as `parked_car_before_clinic` |
| `title`, `subtitle`, `skeptic_note`, `transcript` | Text |
| `duration_seconds` | 60 to 260 |
| `evidence_mechanism` | `cyclic_sighing_rct`, `act_cognitive_defusion`, `threat_system_compassion`, `dyadic_coping`, `cbt_i_stimulus_control` or `somatic_pmr` |
| `citation_url` | The study |
| `haptic_pattern` | `cycles` (3 to 24), `inhale_ms`, `exhale_ms` and `pause_ms` (500 to 8,000), `top_up_inhale_ms` (0, or 500 to 8,000) and `intensity_milli` (200 to 850) |
| `audio` | A recording, or null. With null, the device reads the transcript. |

A recording has a `url`, a `sha256`, `duration_seconds` up to 260, `bytes` up to 1,500,000, a `voice_id` and the codec `aac-lc-64k-mono-48k`. Its file name has to be the reset's `id` plus the first 12 digits of its own digest, under `https://readsteadyish.com/audio/v1/`. A new recording therefore always has a new address, and no cache can serve the old one.

### Texts, questions and numbers

`shield_scripts` have a `category` (`updates_no_interrogation`, `concrete_errand_delegation`, `shutting_down_unsolicited_cures` or `holding_boundaries_rest`), a `title`, a `prompt_hint` and a `body`. The body may hold the blanks `[Name]`, `[Partner]` and `[Day]`, which the reader fills in on the device.

`still_us_prompts` have a `title`, a `body` and `minutes` from 1 to 30.

`crisis_helplines` have a `name`, an `action_label`, a `phone_or_sms` made of digits and hyphens, a `url` and an `availability`.

## Changing the format

A reader skips fields it does not know, and a shared test holds both languages to that. So a new optional field can join version 1 at any time.

Everything else needs a version 2 at its own address, with version 1 still published until nobody runs an app that reads it: a new name in one of the lists above, a field that disappears or changes its meaning, or a wider limit. An older app would refuse the whole guide over any of them.
