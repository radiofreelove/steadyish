Readers pay nothing. While Steadyish runs, only one thing costs money: requests to Google's models. They come out of a credit that the owner already has.

| Limit | Amount |
| --- | --- |
| One request for text | $0.05 |
| One recording | $0.15 |
| One day | $0.60, and $1.50 on the day of the first recordings |
| A warning | $8.00 in a month |
| Full stop | $10.00 in a month |

A normal month should stay under $2.50.

## How the stop works

Before each request the code writes the worst possible price into a ledger. If that does not fit under every limit, or if the ledger cannot be reached, the request is not sent. When the answer comes back, the entry drops to the real price.

Reaching the stop means that no new card or recording is made until next month. Everything that exists stays up.

## Everything else

| What | Costs |
| --- | --- |
| Web server, database and the two checking models at Cloudflare | Nothing, on the free plan |
| GitHub's computers | Nothing, for a public repository |
| Apple's developer program | $99 a year, shared with a sibling app |
| The domain | About $10 to $14 a year |

There are no ads, sponsors, affiliate links or donations. [Costs](https://github.com/radiofreelove/steadyish/blob/main/docs/costs.md) lists the sources of these numbers.
