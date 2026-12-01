const port = Number(Bun.env.PORT ?? 9012);
const host = Bun.env.HOST ?? "127.0.0.1";
const agentToken = Bun.env.GOLDPILOT_AGENT_TOKEN;

type AgentEvent = {
  id?: string;
  agentId?: string;
  type?: string;
  timestamp?: string;
  [key: string]: unknown;
};

const agents = new Map<string, Record<string, unknown>>();
const events: AgentEvent[] = [];
const MAX_EVENTS = 5_000;

function json(data: unknown, status = 200): Response {
  return Response.json(data, { status, headers: { "cache-control": "no-store" } });
}

function authorized(request: Request): boolean {
  if (!agentToken) return false;
  return request.headers.get("authorization") === `Bearer ${agentToken}`;
}

async function parseBody(request: Request): Promise<unknown> {
  try {
    return await request.json();
  } catch {
    return null;
  }
}

const server = Bun.serve({
  hostname: host,
  port,
  async fetch(request) {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return json({ status: "ok", service: "goldpilot-api", version: "0.1.0" });
    }

    if (url.pathname.startsWith("/api/agent/")) {
      if (!authorized(request)) return json({ error: "unauthorized" }, 401);

      if (request.method === "POST" && url.pathname === "/api/agent/heartbeat") {
        const body = await parseBody(request);
        if (!body || typeof body !== "object" || Array.isArray(body)) {
          return json({ error: "invalid heartbeat payload" }, 400);
        }
        const payload = body as Record<string, unknown>;
        const agentId = typeof payload.agentId === "string" ? payload.agentId : "";
        if (!agentId || agentId.length > 100) return json({ error: "agentId is required" }, 400);
        agents.set(agentId, { ...payload, lastSeenAt: new Date().toISOString() });
        return json({ accepted: true, agentId });
      }

      if (request.method === "POST" && url.pathname === "/api/agent/events") {
        const body = await parseBody(request);
        const batch = Array.isArray(body) ? body : [body];
        if (!batch.length || batch.length > 100 || batch.some((item) => !item || typeof item !== "object" || Array.isArray(item))) {
          return json({ error: "expected 1-100 event objects" }, 400);
        }
        for (const item of batch as AgentEvent[]) {
          events.push({ ...item, receivedAt: new Date().toISOString() });
        }
        if (events.length > MAX_EVENTS) events.splice(0, events.length - MAX_EVENTS);
        return json({ accepted: batch.length });
      }

      if (request.method === "GET" && url.pathname === "/api/agent/config") {
        return json({ version: 1, remoteTradingEnable: false, message: "Trading enablement is local to the EA." });
      }

      return json({ error: "not found" }, 404);
    }

    if (request.method === "GET" && url.pathname === "/api/dashboard/agents") {
      return json({ agents: [...agents.values()] });
    }
    if (request.method === "GET" && url.pathname === "/api/dashboard/events") {
      return json({ events: events.slice(-200).reverse() });
    }

    return json({ error: "not found" }, 404);
  },
});

console.log(`GoldPilot API listening on http://${server.hostname}:${server.port}`);
