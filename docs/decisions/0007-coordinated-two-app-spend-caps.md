# 0007: Caps for two apps that share one credit

Status: accepted

Date: 2026-12-24

## Context

The owner has a monthly credit of $40.00 with Google. Two apps draw on it: Chairside and Steadyish. The Google account cannot create another project, so both apps use `gen-lang-client-0965078933`, each with its own key. Google applies its spending cap and its limit of 15 requests a minute to the project and not to a key.

## Decision

Steadyish enforces its own limits in its own database: $10.00 a month with a warning at $8.00, $0.60 a day, $0.05 for a text request and $0.15 for a recording. The twelve first recordings may use $1.50 in a day, once.

`BudgetGuard` writes the worst case into the ledger before each request and lowers the entry when the reply says what it cost. If the entry cannot be written, the request is not sent. Money is counted in whole micro-dollars.

Google's cap of $20.00 for the project is the last line, for the case that our own code is wrong. Steadyish sends at most ten requests a minute, so that Chairside always has room.

[Spending caps](../spending-caps.md) has the math.

## What else we looked at

A project for each app, with its own cap. The account has no room for one.

Counting after each reply. A crash between the request and the entry would hide the cost, and a loop would hide a lot of it.

## Consequences

A crashed run leaves the worst case in the ledger, so we sometimes stop too early and never too late. One app can still use up the shared $20.00 and stop the other. To freeze Steadyish alone, delete its key and leave the cap where it is.

If the account ever gets room for another project, moving Steadyish into it is a change of one key and one line.
