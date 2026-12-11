import { relay, RelayError } from "../../../lib/relay.js";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 120;

export async function POST(req) {
  try {
    const text = await req.text();
    const ip = (req.headers.get("x-forwarded-for") || "").split(",")[0].trim() || req.headers.get("x-real-ip") || "x";
    const host = req.headers.get("x-forwarded-host") || req.headers.get("host");
    const out = await relay({ text, origin: req.headers.get("origin"), host, ip });
    return Response.json(out.body, { status: out.status });
  } catch (e) {
    if (e instanceof RelayError) return Response.json({ success: false, error: e.message }, { status: e.status });
    console.error("ankora:relay", e);
    return Response.json({ success: false, error: "Relay failed" }, { status: 500 });
  }
}

export function GET() {
  return Response.json({ ok: true, network: "testnet" });
}
