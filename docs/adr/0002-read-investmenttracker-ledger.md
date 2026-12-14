# Balances come from InvestmentTracker, read-only

Snapshots and monthly Actuals are read from Alex's InvestmentTracker app by opening its SQLite ledger read-only through its own InvestmentTrackerCore Swift package, rather than via CSV imports, bank aggregation or manual entry. The tracker already holds every account, owner and month-end balance, so re-entering or re-importing would duplicate work and drift. MapleNest never writes to the ledger; if it sees a schema version it doesn't know, it keeps the last data it read and says so.

## Considered Options

- Bank/brokerage aggregation (Wealthica, Plaid): rejected, sends credentials to a third party and costs money.
- A versioned JSON export added to InvestmentTracker: kept as the fallback if reading the database directly proves fragile.
