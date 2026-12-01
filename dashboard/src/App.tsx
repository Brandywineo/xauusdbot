import { useEffect, useState } from "react";
import { Activity, Bot, CircleAlert, RefreshCw, ShieldCheck, Wifi } from "lucide-react";

type Agent = {
  agentId: string;
  symbol?: string;
  timeframe?: string;
  tradingEnabled?: boolean;
  marginMode?: string;
  positions?: number;
  spreadPoints?: number;
  lastSeenAt?: string;
};
type AgentResponse = { agents: Agent[] };
type EventItem = { type?: string; timestamp?: string; receivedAt?: string; message?: string; [key: string]: unknown };

const API = import.meta.env.VITE_API_BASE_URL ?? "";

export default function App() {
  const [agents, setAgents] = useState<Agent[]>([]);
  const [events, setEvents] = useState<EventItem[]>([]);
  const [error, setError] = useState("");
  const [updated, setUpdated] = useState<Date | null>(null);

  async function refresh() {
    try {
      const [agentRes, eventRes] = await Promise.all([
        fetch(`${API}/api/dashboard/agents`, { cache: "no-store" }),
        fetch(`${API}/api/dashboard/events`, { cache: "no-store" }),
      ]);
      if (!agentRes.ok || !eventRes.ok) throw new Error("GoldPilot API is unavailable");
      const agentData = await agentRes.json() as AgentResponse;
      const eventData = await eventRes.json() as { events: EventItem[] };
      setAgents(agentData.agents ?? []);
      setEvents(eventData.events ?? []);
      setError("");
      setUpdated(new Date());
    } catch (err) {
      setError(err instanceof Error ? err.message : "Unable to load telemetry");
    }
  }

  useEffect(() => {
    void refresh();
    const timer = window.setInterval(() => void refresh(), 5000);
    return () => window.clearInterval(timer);
  }, []);

  const online = agents.filter((agent) => agent.lastSeenAt && Date.now() - Date.parse(agent.lastSeenAt) < 45_000).length;
  const positions = agents.reduce((sum, agent) => sum + (agent.positions ?? 0), 0);

  return (
    <main className="shell">
      <header className="topbar">
        <div className="brand"><div className="brand-mark"><Bot size={21} /></div><div><strong>GoldPilot</strong><span>TRADING OPERATIONS</span></div></div>
        <div className="top-actions"><span className="environment"><span /> DEMO ENVIRONMENT</span><button className="icon-button" onClick={() => void refresh()} aria-label="Refresh"><RefreshCw size={17} /></button></div>
      </header>

      <section className="intro">
        <div><p className="eyebrow">OVERVIEW / XAUUSD</p><h1>Trading command center</h1><p className="muted">Monitor the GoldPilot agent running inside your existing MT5 terminal.</p></div>
        <div className="updated">{updated ? `Updated ${updated.toLocaleTimeString()}` : "Waiting for telemetry"}</div>
      </section>

      {error && <div className="alert"><CircleAlert size={17} />{error}. Check that the API is running and VITE_API_BASE_URL is configured.</div>}

      <section className="metrics">
        <Metric icon={<Wifi />} label="AGENTS ONLINE" value={String(online)} detail={`${agents.length} registered`} />
        <Metric icon={<Activity />} label="OPEN EA POSITIONS" value={String(positions)} detail="GoldPilot-owned positions only" />
        <Metric icon={<ShieldCheck />} label="EXECUTION MODE" value="Demo" detail="Live trading not configured" />
        <Metric icon={<Bot />} label="STRATEGY" value="Hybrid" detail="Structure · candles · momentum" />
      </section>

      <section className="panel">
        <div className="panel-heading"><div><h2>MT5 agents</h2><p>Heartbeat and terminal status</p></div><span className="live-label"><span /> AUTO REFRESH · 5 SEC</span></div>
        {agents.length === 0 ? <div className="empty"><Bot size={28} /><strong>No agent heartbeat received</strong><span>Attach GoldPilotEA to an XAUUSD chart in the connected demo terminal and configure its API URL and token.</span></div> :
          <div className="table-wrap"><table><thead><tr><th>AGENT</th><th>SYMBOL</th><th>TIMEFRAME</th><th>POSITIONS</th><th>ACCOUNT MODE</th><th>ENTRIES</th><th>LAST SEEN</th></tr></thead><tbody>
            {agents.map((agent) => {
              const isOnline = !!agent.lastSeenAt && Date.now() - Date.parse(agent.lastSeenAt) < 45_000;
              return <tr key={agent.agentId}><td><strong>{agent.agentId}</strong><small>{isOnline ? "Connected" : "Offline"}</small></td><td>{agent.symbol ?? "—"}</td><td>{agent.timeframe ?? "—"}</td><td>{agent.positions ?? 0}</td><td>{agent.marginMode ?? "—"}</td><td><span className={agent.tradingEnabled ? "pill warning" : "pill safe"}>{agent.tradingEnabled ? "Armed" : "Disabled"}</span></td><td>{agent.lastSeenAt ? new Date(agent.lastSeenAt).toLocaleTimeString() : "—"}</td></tr>;
            })}
          </tbody></table></div>}
      </section>

      <section className="panel">
        <div className="panel-heading"><div><h2>Recent activity</h2><p>Agent telemetry and execution diagnostics</p></div><span className="muted">{events.length} events</span></div>
        {events.length === 0 ? <div className="empty compact"><span>No events received yet. Trade execution remains disabled by default.</span></div> :
          <div className="event-list">{events.slice(0, 30).map((event, index) => <div className="event" key={String(event.id ?? index)}><span className="event-dot" /><div><strong>{event.type ?? "agent.event"}</strong><small>{String(event.message ?? "Telemetry received")}</small></div><time>{event.receivedAt ? new Date(event.receivedAt).toLocaleTimeString() : event.timestamp ?? ""}</time></div>)}</div>}
      </section>
      <footer><span>GoldPilot v0.1.0 · Independent execution system</span><span><ShieldCheck size={14} /> Local EA risk controls remain authoritative</span></footer>
    </main>
  );
}

function Metric({ icon, label, value, detail }: { icon: React.ReactNode; label: string; value: string; detail: string }) {
  return <article className="metric"><div className="metric-icon">{icon}</div><span>{label}</span><strong>{value}</strong><small>{detail}</small></article>;
}
