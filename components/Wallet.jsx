"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import { tr } from "../lib/i18n.js";
import { EXPLORER } from "../lib/config.js";
import Security from "./Security.jsx";

/* the wallet code (Stellar SDK + smart-account-kit) loads only in the browser */
let W = null;
const loadW = () => {
  if (W) return Promise.resolve(W);
  /* dev-only test hook (never in a production build) */
  if (process.env.NODE_ENV !== "production" && typeof window !== "undefined" && window.__ankoraMock) return Promise.resolve((W = window.__ankoraMock));
  return import("../lib/kit.js").then((m) => (W = m));
};

export default function Wallet() {
  const [lang, setLang] = useState("hi");
  const [busy, setBusy] = useState("");
  const [msg, setMsg] = useState(null);           // { kind: "ok"|"err", text, link? }
  const [cid, setCid] = useState(null);           // smart wallet contract id (C…)
  const [bal, setBal] = useState(null);
  const [name, setName] = useState("");
  const [to, setTo] = useState("");
  const [amt, setAmt] = useState("");
  const [ready, setReady] = useState(false);
  const [noPasskey, setNoPasskey] = useState(false);
  const t = useCallback((k) => tr(lang, k), [lang]);
  const started = useRef(false);

  useEffect(() => {
    try { const l = localStorage.getItem("ankora_lang"); if (l === "en" || l === "hi") setLang(l); } catch {}
    if (typeof window !== "undefined" && !window.PublicKeyCredential) setNoPasskey(true);
    if (started.current) return; started.current = true;
    loadW().then((w) => w.restore()).then((id) => { if (id) setCid(id); }).catch(() => {}).finally(() => setReady(true));
  }, []);

  const refresh = useCallback(async (id) => {
    const w = await loadW();
    try { setBal(await w.balance(id || cid)); } catch { setBal(null); }
  }, [cid]);
  useEffect(() => { if (cid) refresh(cid); }, [cid, refresh]);

  const fail = useCallback((e) => {
    const w = W;
    if (w && w.cancelled(e)) setMsg({ kind: "err", text: t("cancelled") });
    else if (e && e.code === "no_wallet") setMsg({ kind: "err", text: t("no_wallet") });
    else if (/credential manager|NotSupportedError|InvalidStateError|UnknownError/i.test(((e && e.name) || "") + " " + String((e && e.message) || e))) setMsg({ kind: "err", text: t("pk_setup") });
    else if (/Failed to fetch|NetworkError|Load failed|timeout/i.test(String((e && e.message) || e))) setMsg({ kind: "err", text: t("net_err") });
    else setMsg({ kind: "err", text: t("error") + ": " + String((e && e.message) || e).slice(0, 200) });
  }, [t]);

  const run = async (label, fn) => {
    if (busy) return;
    setBusy(label); setMsg(null);
    try { await fn(); } catch (e) { fail(e); } finally { setBusy(""); }
  };

  const switchLang = () => { const l = lang === "hi" ? "en" : "hi"; setLang(l); try { localStorage.setItem("ankora_lang", l); } catch {} };

  const onCreate = () => run("creating", async () => {
    const w = await loadW();
    const id = await w.createWallet(name.trim() || "Ankora user");
    setCid(id);
  });
  const onLogin = () => run("logging", async () => {
    const w = await loadW();
    setCid(await w.login());
  });
  const onFund = () => run("funding", async () => {
    const w = await loadW();
    const r = await w.fund();
    setMsg({ kind: "ok", text: t("funded"), link: r.hash ? `${EXPLORER}/tx/${r.hash}` : null });
    await refresh();
  });
  const onSend = (ev) => {
    ev.preventDefault();
    run("sending", async () => {
      const w = await loadW();
      const a = Number(String(amt).replace(",", "."));
      if (!w.validAddress(to)) { setMsg({ kind: "err", text: t("bad_addr") }); return; }
      if (!(a > 0) || a > 10000) { setMsg({ kind: "err", text: t("bad_amt") }); return; }
      const hash = await w.send(to, a);
      setMsg({ kind: "ok", text: `${t("sent")}: ${a} XLM`, link: `${EXPLORER}/tx/${hash}` });
      setAmt("");
      await refresh();
    });
  };
  const onLogout = () => run("", async () => { const w = await loadW(); await w.logout(); setCid(null); setBal(null); });
  const copy = async () => { try { await navigator.clipboard.writeText(cid); setMsg({ kind: "ok", text: t("copied") }); } catch {} };
  const share = async () => {
    const text = `${t("share_text")}\n${cid}`;
    try { if (navigator.share) { await navigator.share({ title: "Ankora", text }); return; } } catch { return; }
    try { await navigator.clipboard.writeText(text); setMsg({ kind: "ok", text: t("copied") }); } catch {}
  };

  return (
    <main className="wrap" lang={lang}>
      <header className="top">
        <span className="tag">{t("tag")}</span>
        <button className="link" onClick={switchLang}>{t("lang")}</button>
      </header>
      <h1 className="title">{t("title")}</h1>
      <p className="lead">{t("lead")}</p>
      <p className="note">{t("test_note")}</p>

      {noPasskey && <p className="msg err">{t("no_passkey")}</p>}

      {!ready ? <p className="muted">…</p> : !cid ? (
        <section className="card">
          <label htmlFor="nm">{t("name")}</label>
          <input id="nm" value={name} maxLength={40} placeholder={t("name_ph")} onChange={(e) => setName(e.target.value)} />
          <button className="btn pri" disabled={!!busy || noPasskey} onClick={onCreate}>{busy === "creating" ? t("creating") : t("create")}</button>
          <button className="btn" disabled={!!busy || noPasskey} onClick={onLogin}>{busy === "logging" ? t("logging") : t("login")}</button>
        </section>
      ) : (
        <>
          <section className="card">
            <b>{t("my_wallet")}</b>
            <div className="row"><span className="muted">{t("address")}</span>
              <code className="addr" data-testid="cid">{cid}</code>
              <button className="link" onClick={copy}>{t("copy")}</button>
              <button className="link" onClick={share}>{t("share")}</button></div>
            <div className="bal"><span className="muted">{t("balance")}</span>
              <span className="n">{bal == null ? "—" : bal.toLocaleString(undefined, { maximumFractionDigits: 7 })} XLM</span>
              <button className="link" onClick={() => refresh()}>{t("refresh")}</button></div>
            <button className="btn" disabled={!!busy} onClick={onFund}>{busy === "funding" ? t("funding") : t("fund")}</button>
            <a className="link" href={`${EXPLORER}/contract/${cid}`} target="_blank" rel="noreferrer">{t("view_wallet")}</a>
          </section>
          <form className="card" onSubmit={onSend}>
            <b>{t("send_title")}</b>
            <label htmlFor="to">{t("to")}</label>
            <input id="to" value={to} onChange={(e) => setTo(e.target.value)} autoComplete="off" spellCheck={false} />
            <label htmlFor="amt">{t("amount")}</label>
            <input id="amt" value={amt} inputMode="decimal" onChange={(e) => setAmt(e.target.value)} />
            <button className="btn pri" disabled={!!busy} type="submit">{busy === "sending" ? t("sending") : t("send")}</button>
          </form>
          <Security t={t} cid={cid} busy={busy} run={run} loadW={loadW} msg={msg} setMsg={setMsg} />
          <button className="btn flat" disabled={!!busy} onClick={onLogout}>{t("logout")}</button>
        </>
      )}

      {msg && <p className={`msg ${msg.kind}`} role="status">{msg.text}{msg.link && <> · <a href={msg.link} target="_blank" rel="noreferrer">{t("view_tx")}</a></>}</p>}

      <section className="how">
        <b>{t("how_title")}</b>
        <ol>{["how_1", "how_2", "how_3", "how_4"].map((k) => <li key={k}>{t(k)}</li>)}</ol>
      </section>
      <footer className="foot">Infinora Labs · Apache-2.0 · <a href="https://github.com/Infinora-Labs/ankora">GitHub</a></footer>
    </main>
  );
}
