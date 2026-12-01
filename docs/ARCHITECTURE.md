# Architecture and connection boundaries

## Reuse the existing terminal, not InvestFund's bridge API

The existing InvestFund integration is a read-only bridge: it observes the already logged-in MT5 terminal/account and reports snapshots to InvestFund. GoldPilot does not change that bridge or call InvestFund endpoints.

Run GoldPilotEA as a second EA on a separate XAUUSD chart inside the same already-connected MT5 terminal. The terminal supplies the authenticated broker session. GoldPilot trades only positions tagged with its own Magic Number and comment prefix.

This is the least-coupled way to reuse the same MT5 connection while keeping GoldPilot independently deployable. It does not require storing broker credentials in GoldPilot.

## Components

1. **MT5 EA (execution authority)**
   - Reads XAUUSD ticks and closed candles.
   - Computes deterministic hybrid signal score locally.
   - Applies spread, position-count, volume, margin and stop-distance checks.
   - Places orders only when explicitly enabled.
   - Manages its own positions locally, including while API connectivity is lost.
   - Sends telemetry to the GoldPilot API; telemetry failure never blocks stop management.

2. **GoldPilot API (Bun/TypeScript)**
   - Independent service and configuration.
   - Receives heartbeat and execution telemetry.
   - Stores no broker credentials.
   - Does not directly submit broker orders.
   - Any future remote command is a request which the EA must validate against local safety rules.

3. **Dashboard (planned)**
   - Reads GoldPilot API state.
   - Displays account/agent connectivity, EA-owned positions, execution events and risk status.
   - Remote controls can pause new entries; they must never disable protective management.

## Safety and ownership

- Dedicated Magic Number, default 731201.
- Only XAUUSD positions carrying that Magic Number are managed.
- Never close or modify InvestFund or manual positions.
- Trading disabled by default.
- Fixed lot sizing in initial release; no martingale or loss-based size escalation.
- Maximum position count and daily-loss guard.
- Every trade request checks the broker return code.
- Existing protective stops are never loosened.
- API outage does not stop local position management.

## Netting versus hedging

MT5 hedging accounts can hold multiple independent positions on one symbol. Netting accounts aggregate exposure by symbol. On a netting account, a separate EA cannot guarantee isolated ownership of a shared XAUUSD position. GoldPilot should refuse to open trades on a netting account if another XAUUSD position exists. Confirm account margin mode before any demo forward test.

## Rollout

1. Compile and inspect the EA in MetaEditor.
2. Run Strategy Tester with trading logic reviewed independently. WebRequest is not available in Strategy Tester, so API communication must be tested separately on demo.
3. Attach to a separate XAUUSD chart in the existing InvestFund terminal.
4. Confirm the account is demo and confirm margin mode.
5. Leave trading disabled; verify heartbeat, signal diagnostics and position isolation.
6. Enable trading only after explicit operator action and demo forward testing.
