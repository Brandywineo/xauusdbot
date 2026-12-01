# EA ↔ GoldPilot API protocol (v1)

Base URL is configured in the EA input. Only HTTPS should be used outside localhost development.

Authentication: `Authorization: Bearer <GOLDPILOT_AGENT_TOKEN>`. Store the token in the EA input or terminal-protected configuration; do not commit it. Rotate it if exposed. Production should move to per-agent credentials and signed requests with timestamp/nonce replay protection.

## POST /api/agent/heartbeat

Example body:

```json
{
  "agentId": "mt5-demo-gold-01",
  "terminal": "MetaTrader 5",
  "accountLogin": "redacted",
  "server": "broker-demo",
  "symbol": "XAUUSD",
  "timeframe": "M5",
  "tradingEnabled": false,
  "bid": 0,
  "ask": 0,
  "spreadPoints": 0,
  "marginMode": "hedging",
  "positions": 0,
  "timestamp": "ISO-8601"
}
```

The EA should avoid sending account balance/equity or credentials. Login may be masked before transmission.

## POST /api/agent/events

Accepts one event object or an array of events. Events include signal evaluations, order request results, confirmed deals, stop modifications, risk blocks and errors. Use broker ticket/deal identifiers for deduplication.

## GET /api/agent/config

Returns safe non-secret display configuration only. The initial release does not accept remote trade-enable commands. Trading enablement remains a local EA input.

## Responses

- 200: accepted.
- 400: invalid payload.
- 401: missing/invalid token.
- 429: rate limited.
- 5xx: temporary server failure; EA retries later with bounded frequency.

Telemetry is best-effort. It must never block local stop management or cause duplicate order submissions.
