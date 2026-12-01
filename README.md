# GoldPilot

Standalone XAUUSD automated trading system for MetaTrader 5.

GoldPilot is intentionally separate from InvestFund. It runs as an Expert Advisor inside the same existing MT5 terminal/demo account used by InvestFund, while maintaining its own strategy identity, Magic Number, backend, database and dashboard.

## Safety status

**Trading is disabled by default.** The initial EA is a development scaffold. It must be compiled, reviewed, backtested and forward-tested on the demo account before enabling order placement. No profitability is implied.

## Architecture

- `mt5/Experts/GoldPilotEA.mq5`: native MQL5 EA; local risk checks, signal evaluation, order execution and protective stop management.
- `backend/`: Bun + TypeScript API, separate from InvestFund.
- `docs/`: architecture, protocol and rollout notes.
- `dashboard/`: reserved for the React dashboard implementation.

The EA is the execution authority. Existing positions continue to be managed locally if the GoldPilot API is unavailable. The API is not allowed to bypass EA risk limits.

## MT5 connection reuse

Attach GoldPilotEA to a separate XAUUSD chart in the existing InvestFund MT5 terminal. It uses the terminal's already-authenticated broker session. Do not copy or store the broker password in this repository or the GoldPilot backend.

The existing InvestFund read-only bridge remains unchanged. GoldPilot has its own EA-to-API HTTPS channel. Add the GoldPilot API origin to MT5: Tools → Options → Expert Advisors → Allow WebRequest for listed URL.

## Development

Backend (defaults to 127.0.0.1:9009):

```bash
bun install
bun run dev
```

EA: open `mt5/Experts/GoldPilotEA.mq5` in MetaEditor, compile, and attach to a demo XAUUSD chart. Keep `InpEnableTrading=false` until all safety and test gates are complete.

## Initial design

- Hybrid signal scoring: structure, candle pattern, trend, momentum and rejection/liquidity evidence.
- BUY and SELL signal support.
- Break-even, ATR and step trailing.
- Position ownership by dedicated Magic Number.
- Hedging-aware position iteration; netting accounts require special care because positions are aggregated by symbol.
- Authenticated heartbeat and telemetry to the standalone API.
- Backend commands are advisory requests; the EA validates every command locally.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/PROTOCOL.md](docs/PROTOCOL.md).
