# GoldPilot development

This repository contains two independently runnable applications and the MT5 Expert Advisor.

## API

```bash
cd backend
cp .env.example .env
# Set GOLDPILOT_AGENT_TOKEN to a long random secret
bun install
bun run dev
``

The API listens on `127.0.0.1:9009` by default. The EA's default telemetry URL is `http://127.0.0.1:9009`; plain HTTP is accepted only for loopback addresses. Use HTTPS for remote endpoints.

## Dashboard

In another terminal:

```bash
cd dashboard
bun install
bun run dev
``

Vite proxies `/api` requests to the local API. Open the URL printed by Vite.

## MT5

Compile `mt5/Experts/GoldPilotEA.mq5` in MetaEditor. Attach it to a separate XAUUSD chart in the existing InvestFund-connected MT5 terminal. Configure the API URL and agent token. Add the API origin to MT5's allowed WebRequest URLs.

Keep `InpEnableTrading=false`. The first milestone is connection/telemetry validation and code review, not live execution.

## Current limitations

- API state is in-memory; PostgreSQL persistence is the next backend milestone.
- Dashboard is read-only; remote trading controls are intentionally absent.
- EA heartbeat is implemented; execution-event batching and durable event storage are next.
- Daily loss baseline currently initializes on EA start and rolls at broker-server midnight; persistent daily risk accounting is required before production.
- Strategy logic is an initial deterministic scoring scaffold, not a validated profitable strategy.
- MQL5 compilation and MT5 Strategy Tester validation must be performed in MetaEditor/MT5.
