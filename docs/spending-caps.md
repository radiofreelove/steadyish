# Spending caps

Steadyish pays for one thing: requests to Google's Gemini API. The money comes out of a $40.00 monthly credit that the owner already has and that a sibling app, Chairside, uses too. Four limits keep the two apps inside it, and each limit works without the others.

## Four limits

| Limit | Amount | Who enforces it |
| --- | --- | --- |
| One request | $0.05 for text, $0.15 for a recording | Our code, before the request |
| One day | $0.60, or $1.50 on the day of the first recordings | Our ledger, in the same statement that writes the entry |
| One month | $10.00, with a warning at $8.00 | Our ledger, the same way |
| One month, both apps together | $20.00 | Google AI Studio |

Days and months follow UTC. The amounts are in [`config/ai_models.json`](../config/ai_models.json), and the repository checks refuse a monthly stop higher than $10.00.

## Count first, then ask

1. The guard works out the worst case for a request: every two bytes of the prompt count as one token, and every token the answer may have counts as used.
2. If that does not fit under all three of our limits, nothing is sent.
3. The guard writes the worst case into the ledger. If the database does not answer, nothing is sent.
4. The request goes out.
5. When the answer says what it used, the entry drops to the real cost, rounded up. If the answer gets lost, the worst case stays in the books. It drops to zero only when the request never left, or when Google refused it before doing any work.

All amounts are whole micro-dollars, so there is nothing to round away. One statement checks the caps and writes the entry, which means that two runs cannot slip under a cap together.

## What things cost

| What | Price per million tokens | Worst case for one request |
| --- | --- | --- |
| Text in | $1.50 | Depends on the length of the source |
| Text out, thinking included | $7.50 | $0.009 to sort stories, $0.031 for a draft |
| Voice, text in | $1.00 | Less than $0.01 |
| Voice, audio out | $18.00, or $0.0045 for ten seconds | $0.117 for the longest clip |

Google's [price page](https://aistudio.google.com/docs/pricing) still shows half as much for the voice through December 31, 2026 (read on December 24, 2026). The ledger uses the higher price from the first day.

A two-minute recording costs about $0.054. All 12 come to about $0.64, which `dart run steadyish_engine bootstrap-resets --dry-run` works out without spending anything. A normal month has eight or nine Weekly Drop runs and a few new recordings, and the plan expects it to stay under $2.50.

## Other brakes

- A day has at most 20 sorting requests, 8 drafts and 12 recordings, and a run makes at most 3 recordings.
- We send at most 10 requests a minute. Google allows 15 for both apps together.
- The two auditors run on Cloudflare's free plan, which gives 10,000 neurons a day. Our ledger stops at 8,000.
- Every workflow that can spend money waits its turn in one queue, so two of them never run at once.

## When the money runs low

The spend watchdog looks at the ledger every evening. At $8.00 it opens an issue called `spend-warning`, and paid work goes on. When the month reaches its stop, or less than one recording is left, it opens `spend-halted`. New cards and recordings then wait for the next month. The guide, the resets, the texts and every finished card stay up, because none of them needs a paid request.

To see where the money went:

```bash
dart run steadyish_engine spend-report --month 2027-01
```

## Two apps, one project

Steadyish and Chairside use the same Google project, `gen-lang-client-0965078933`, because the account has no room for another one. Each app has its own key and its own ledger, and neither ledger sees the other. Google's $20.00 cap and its 15 requests a minute apply to both, so one busy app can stop the other for the rest of a month. We accept that. The two apps together are expected to use less than $12.00, and $20.00 is half of the credit.

If a key leaks or something runs wild, [playbook 4](operations.md#playbook-4-freeze-all-spending) stops Steadyish and leaves Chairside running.
