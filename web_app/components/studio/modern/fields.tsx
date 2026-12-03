"use client";
import React, { useState } from "react";
import { Upload, ArrowUp, ArrowDown, Trash2 } from "lucide-react";
import { apiUploadMedia, resolveMediaUrl } from "@/lib/api-client";
import { modernMediaIssue, type ModernRecord } from "@/lib/modern-document";
import s from "./modern-studio.module.css";
import { friendlyModernError } from "@/lib/modern-feedback";
export function Field({
  label,
  value,
  onChange,
  multiline = false,
  type = "text",
  placeholder = "",
  min,
  max,
}: {
  label: string;
  value: any;
  onChange: (v: string) => void;
  multiline?: boolean;
  type?: string;
  placeholder?: string;
  min?: number;
  max?: number;
}) {
  return (
    <label className={s.field}>
      <span>{label}</span>
      {multiline ? (
        <textarea
          value={value ?? ""}
          onChange={(e) => onChange(e.target.value)}
          placeholder={placeholder}
        />
      ) : (
        <input
          type={type}
          value={value ?? ""}
          onChange={(e) => onChange(e.target.value)}
          placeholder={placeholder}
          min={min}
          max={max}
        />
      )}
    </label>
  );
}
export function Select({
  label,
  value,
  onChange,
  options,
}: {
  label: string;
  value: any;
  onChange: (v: string) => void;
  options: { value: string; label: string }[];
}) {
  const all = options.some((o) => o.value === String(value ?? ""))
    ? options
    : [
        { value: String(value ?? ""), label: String(value || "Pilih") },
        ...options,
      ];
  return (
    <label className={s.field}>
      <span>{label}</span>
      <select
        aria-label={label}
        value={value ?? ""}
        onChange={(e) => onChange(e.target.value)}
      >
        {all.map((o) => (
          <option key={o.value} value={o.value}>
            {o.label}
          </option>
        ))}
      </select>
    </label>
  );
}
export function MediaField({
  label,
  value,
  onChange,
  kind = "image",
}: {
  label: string;
  value: string;
  onChange: (v: string) => void;
  kind?: "image" | "audio" | "video";
}) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  return (
    <div>
      <Field
        label={label}
        value={value}
        onChange={onChange}
        placeholder={kind === "video" ? "URL video yang sudah tersedia" : "URL media atau unggah berkas"}
      />
      {modernMediaIssue(value) && <p role="alert" className={s.error}>{modernMediaIssue(value)}</p>}
      {kind === "video" ? <p className={s.muted}>Gunakan URL video yang sudah tersedia. Unggahan video belum tersedia; tambahkan transkrip agar adegan tetap dapat dibaca.</p> : <label className={s.button}>
        <Upload size={14} />
        {busy ? "Mengunggah..." : "Unggah " + kind}
        <input
          className={s.sr}
          type="file"
          accept={kind + "/*"}
          disabled={busy}
          onChange={async (e) => {
            const file = e.target.files?.[0];
            if (!file) return;
            setBusy(true);
            setError("");
            try {
              const res = await apiUploadMedia(
                file,
                kind === "audio" ? "audio" : "page",
              );
              const url =
                res.data?.path || res.data?.public_url || res.data?.url;
              if (!res.success || !url)
                throw Object.assign(new Error("Berkas belum tersimpan."),{statusCode:res.statusCode});
              onChange(url);
            } catch (err) {
              setError(friendlyModernError(err,"Berkas belum terunggah. Periksa koneksi dan ukuran berkas, lalu coba lagi."));
            } finally {
              setBusy(false);
              e.target.value = "";
            }
          }}
        />
      </label>}
      {error && (
        <p role="alert" className={s.error}>
          {error}
        </p>
      )}
      {kind === "image" && value && (
        <img
          className={s.mediaPreview}
          src={resolveMediaUrl(value)}
          alt={label}
        />
      )}
    </div>
  );
}
export function MoveButtons({
  index,
  length,
  onMove,
  onDelete,
  name = "item",
}: {
  index: number;
  length: number;
  onMove: (to: number) => void;
  onDelete: () => void;
  name?: string;
}) {
  return (
    <div className={s.actions}>
      <button
        className={s.icon}
        disabled={index === 0}
        onClick={() => onMove(index - 1)}
        aria-label={"Naikkan " + name}
        title={"Naikkan " + name}
      >
        <ArrowUp size={16} />
      </button>
      <button
        className={s.icon}
        disabled={index === length - 1}
        onClick={() => onMove(index + 1)}
        aria-label={"Turunkan " + name}
        title={"Turunkan " + name}
      >
        <ArrowDown size={16} />
      </button>
      <button
        className={s.icon}
        onClick={onDelete}
        aria-label={"Hapus " + name}
        title={"Hapus " + name}
      >
        <Trash2 size={16} />
      </button>
    </div>
  );
}
export function moved<T>(list: T[], from: number, to: number): T[] {
  if (to < 0 || to >= list.length) return list;
  const result = [...list];
  const [item] = result.splice(from, 1);
  result.splice(to, 0, item);
  return result;
}
export function LinesEditor({
  lines,
  onChange,
  people,
  label = "Pesan",
}: {
  lines: ModernRecord[];
  onChange: (v: ModernRecord[]) => void;
  people: ModernRecord[];
  label?: string;
}) {
  const [sender, setSender] = useState("them");
  const [text, setText] = useState("");
  const senders = [
    { value: "me", label: "Pemilik HP" },
    { value: "them", label: "Lawan bicara" },
    ...people.map((p) => ({ value: p.id, label: p.name })),
  ];
  const patch = (index: number, update: ModernRecord) =>
    onChange(lines.map((l, i) => (i === index ? { ...l, ...update } : l)));
  return (
    <div>
      <div className={s.row}>
        <h3>
          {label} ({lines.length})
        </h3>
      </div>
      {lines.map((line, i) => (
        <div className={s.card} key={line.id || i}>
          <div className={s.row}>
            <strong className={s.muted}>
              {label} {i + 1}
            </strong>
            <MoveButtons
              index={i}
              length={lines.length}
              onMove={(to) => onChange(moved(lines, i, to))}
              onDelete={() => onChange(lines.filter((_, n) => n !== i))}
              name={label + " " + (i + 1)}
            />
          </div>
          <Select
            label="Pengirim"
            value={line.sender}
            options={senders}
            onChange={(v) => patch(i, { sender: v })}
          />
          <Field
            label="Isi pesan"
            value={line.text}
            onChange={(v) => patch(i, { text: v })}
            multiline
          />
          <details>
            <summary className={s.muted}>Waktu, media, dan ketik-hapus</summary>
            <div className={s.grid}>
              <Field
                label="Waktu pesan"
                value={line.time}
                onChange={(v) => patch(i, { time: v })}
              />
              <Field
                label="Jeda (ms)"
                value={line.delay_ms || 0}
                type="number"
                min={0}
                max={30000}
                onChange={(v) => patch(i, { delay_ms: Number(v) })}
              />
            </div>
            <Field
              label="Draf ketik-hapus, satu per baris"
              value={(line.drafts || []).join("\n")}
              multiline
              onChange={(v) =>
                patch(i, { drafts: v.split("\n").filter(Boolean) })
              }
            />
            <MediaField
              label="Lampiran pesan"
              value={line.media_url || ""}
              onChange={(v) => patch(i, { media_url: v })}
            />
          </details>
          <button
            className={s.button}
            onClick={() =>
              onChange([
                ...lines.slice(0, i + 1),
                { sender: line.sender, text: "" },
                ...lines.slice(i + 1),
              ])
            }
          >
            Sisip pesan setelah ini
          </button>
        </div>
      ))}
      <div className={s.card}>
        <div className={s.actions}>
          {senders.map((o) => (
            <button
              key={o.value}
              className={sender === o.value ? s.primary : s.button}
              onClick={() => setSender(o.value)}
            >
              {o.label}
            </button>
          ))}
        </div>
        <Field
          label={"Tulis " + label.toLowerCase()}
          value={text}
          onChange={setText}
          multiline
          placeholder="Ketik dialog di sini..."
        />
        <button
          className={s.primary}
          disabled={!text.trim()}
          onClick={() => {
            onChange([...lines, { sender, text: text.trim() }]);
            setText("");
          }}
        >
          Tambah {label.toLowerCase()}
        </button>
      </div>
    </div>
  );
}
