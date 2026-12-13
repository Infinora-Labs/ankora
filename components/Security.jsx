"use client";
import { useCallback, useEffect, useState } from "react";
import { newBackupKey, confirmTail, groupSecret, short, CHECK_LEN } from "../lib/recovery.js";
import { EXPLORER } from "../lib/config.js";

/* v0.2 — keys on the wallet, a second passkey, and the Recovery Kit.
   The Recovery Kit secret lives only in this component's memory while the
   owner writes/prints it; it is never stored, logged or sent anywhere. */
export default function Security({ t, cid, busy, run, loadW, msg, setMsg }) {
  const [k, setK] = useState(null);          // { passkeys, backups, other }
  const [kit, setKit] = useState(null);      // { pub, secret, made } while the sheet is open
  const [typed, setTyped] = useState("");
  const [dev, setDev] = useState("");

  const load = useCallback(async () => {
    try { const w = await loadW(); setK(await w.keys()); } catch { setK(null); }
  }, [loadW]);
  useEffect(() => { load(); }, [cid, load]);

  const close = () => { setKit(null); setTyped(""); };

  const onDevice = () => run("device", async () => {
    const w = await loadW();
    const hash = await w.addDevice(dev.trim() || "Ankora device");
    setMsg({ kind: "ok", text: t("dev_added"), link: `${EXPLORER}/tx/${hash}` });
    setDev("");
    await load();
  });

  const onActivate = () => run("kit", async () => {
    if (!confirmTail(kit.secret, typed)) { setMsg({ kind: "err", text: t("kit_tail_bad") }); return; }
    const w = await loadW();
    const hash = await w.addBackupKey(kit.pub);
    close();
    setMsg({ kind: "ok", text: t("kit_on"), link: `${EXPLORER}/tx/${hash}` });
    await load();
  });

  const date = new Date().toISOString().slice(0, 10);

  return (
    <section className="card">
      <b>{t("sec_title")}</b>
      <p className="muted">{t("sec_lead")}</p>
      <div className="keys" data-testid="keys">
        <span>🔑 {t("k_passkeys")}: <b>{k ? k.passkeys : "—"}</b></span>
        <span>🛡️ {t("k_backups")}: <b>{k ? k.backups.length : "—"}</b></span>
        <button className="link" onClick={load}>{t("refresh")}</button>
      </div>
      {k && k.backups.map((g) => <code key={g} className="addr">{t("k_backup_one")}: {short(g, 8)}</code>)}
      {k && k.passkeys < 2 && !k.backups.length && <p className="msg warn">{t("sec_warn")}</p>}

      <label htmlFor="dev">{t("dev_name")}</label>
      <input id="dev" value={dev} maxLength={40} placeholder={t("dev_ph")} onChange={(e) => setDev(e.target.value)} />
      <button className="btn" disabled={!!busy} onClick={onDevice}>{busy === "device" ? t("dev_adding") : t("dev_add")}</button>
      <p className="muted">{t("dev_help")}</p>

      <button className="btn pri" disabled={!!busy} onClick={() => { setTyped(""); setKit({ ...newBackupKey(), made: date }); }}>{t("kit_make")}</button>

      {kit && (
        <div className="sheet" role="dialog" aria-modal="true">
          <div className="kit" data-testid="kit">
            <h2>{t("kit_title")}</h2>
            <p className="kitwarn">{t("kit_warn")}</p>
            <dl>
              <dt>{t("kit_wallet")}</dt><dd><code>{cid}</code></dd>
              <dt>{t("kit_pub")}</dt><dd><code>{kit.pub}</code></dd>
              <dt>{t("kit_secret")}</dt><dd><code className="secret" data-testid="secret">{groupSecret(kit.secret)}</code></dd>
              <dt>{t("kit_date")}</dt><dd>{kit.made} · Stellar testnet</dd>
            </dl>
            <h3>{t("will_title")}</h3>
            <p>{t("will_lead")}</p>
            <dl className="fill">
              <dt>{t("will_owner")}</dt><dd>______________________________</dd>
              <dt>{t("will_nominee")}</dt><dd>______________________________</dd>
              <dt>{t("will_where")}</dt><dd>______________________________</dd>
            </dl>
            <ol>{["will_1", "will_2", "will_3", "will_4"].map((x) => <li key={x}>{t(x)}</li>)}</ol>
            <p className="muted">Ankora · Infinora Labs · github.com/Infinora-Labs/ankora</p>
          </div>
          <div className="sheetbar">
            <button className="btn" onClick={() => window.print()}>{t("kit_print")}</button>
            <label htmlFor="tail">{t("kit_tail").replace("{n}", CHECK_LEN)}</label>
            <input id="tail" value={typed} maxLength={CHECK_LEN + 2} autoComplete="off" spellCheck={false} onChange={(e) => setTyped(e.target.value)} />
            <button className="btn pri" disabled={!!busy || !confirmTail(kit.secret, typed)} onClick={onActivate}>{busy === "kit" ? t("kit_adding") : t("kit_activate")}</button>
            <button className="btn flat" disabled={!!busy} onClick={close}>{t("kit_cancel")}</button>
            {msg && msg.kind === "err" && <p className="msg err" role="status">{msg.text}</p>}
          </div>
        </div>
      )}
    </section>
  );
}
