import { useMemo, useState } from "react";
import qrcode from "qrcode-generator";
import { usePrefs } from "../prefs";
import { Modal } from "./Modal";

/** Shows an invite as a QR code of a link that opens Hivvo (web, or the Android app if installed). */
export function QrModal({ code, name, onClose }: { code: string; name: string; onClose: () => void }) {
  const { t } = usePrefs();
  const [copied, setCopied] = useState(false);
  const link = `${location.origin}/join/${code}`;

  const svg = useMemo(() => {
    const qr = qrcode(0, "M");
    qr.addData(link);
    qr.make();
    return qr.createSvgTag({ cellSize: 6, margin: 3, scalable: true });
  }, [link]);

  async function copy() {
    try {
      await navigator.clipboard.writeText(link);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      // Clipboard can be blocked; the link is visible below anyway.
    }
  }

  return (
    <Modal title={t("qrTitle")} onClose={onClose}>
      <p className="qr-name" dir="auto">{name}</p>
      {/* The SVG comes from our own generator, not from user input. */}
      <div className="qr-box" dangerouslySetInnerHTML={{ __html: svg }} />
      <p className="qr-hint">{t("qrHint")}</p>
      <code className="qr-link" dir="ltr">{link}</code>
      <div className="modal-actions">
        <button className="btn" onClick={onClose}>{t("cancel")}</button>
        <button className="btn primary" onClick={copy}>{copied ? t("copied") : t("copyLink")}</button>
      </div>
    </Modal>
  );
}
