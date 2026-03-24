"use client";
import React from "react";
import { AU_APPS, minuteToClock, clockToMinute } from "@/lib/au-schema";
import {
  characterList,
  modernId,
  replaceCharacters,
  type ModernDocument,
  type ModernRecord,
} from "@/lib/modern-document";
import { modernAppStatus, modernAppStatusKeys, withModernAppStatus } from "@/lib/modern-flow";
import { Field, Select, MediaField, MoveButtons, moved } from "./fields";
import s from "./modern-studio.module.css";
export function DetailEditor({
  document: doc,
  onChange,
}: {
  document: ModernDocument;
  onChange: (d: ModernDocument) => void;
}) {
  const device = doc.phone.device || {};
  const home = device.home_screen || {};
  const patch = (p: ModernRecord) =>
    onChange({ ...doc, phone: { ...doc.phone, device: { ...device, ...p } } });
  const patchHome = (p: ModernRecord) =>
    patch({ home_screen: { ...home, ...p } });
  const appName=(id:string)=>id==="chat"?AU_APPS[device.chat_app||"whatsapp"]||"Chat":AU_APPS[id]||id;
  const aliases=(id:string)=>id==="chat"?device.chat_app||"whatsapp":id;
  const placed = new Map<string, string>();
  for (const id of [...(home.apps || []), ...(home.dock || []), ...(home.widgets || [])]) {
    const key = modernAppStatusKeys(doc.phone, id)[0];
    if (!placed.has(key)) placed.set(key, id);
  }
  return (
    <>
      <div className={s.panel}>
        <h2>Detail cerita</h2>
        <p className={s.muted}>
          Tentukan ponsel yang akan dipegang pembaca dalam episode ini.
        </p>
        <Field
          label="Judul di layar pembaca"
          value={doc.phone.meta?.title || ""}
          onChange={(v) =>
            onChange({
              ...doc,
              phone: { ...doc.phone, meta: { ...doc.phone.meta, title: v } },
            })
          }
        />
        <Field
          label="Deskripsi episode"
          value={doc.phone.meta?.description || ""}
          multiline
          onChange={(v) =>
            onChange({
              ...doc,
              phone: {
                ...doc.phone,
                meta: { ...doc.phone.meta, description: v },
              },
            })
          }
        />
        <div className={s.grid}>
          <Field
            label="Nama pemilik HP"
            value={device.owner || ""}
            onChange={(v) => patch({ owner: v })}
          />
          <Field
            label="Nama perangkat"
            value={device.name || ""}
            onChange={(v) => patch({ name: v })}
          />
          <Field
            label="Kota cerita"
            value={device.city || ""}
            onChange={(v) => patch({ city: v })}
          />
          <Field
            label="Tanggal cerita"
            value={device.start_date || ""}
            onChange={(v) => patch({ start_date: v })}
            placeholder="Senin, 16 November 2026"
          />
          <Field
            label="Jam cerita"
            value={minuteToClock(device.start_minute ?? 0)}
            type="time"
            onChange={(v) => patch({ start_minute: clockToMinute(v) })}
          />
          <Select
            label="Tampilan"
            value={device.appearance || "dark"}
            options={[
              { value: "dark", label: "Gelap" },
              { value: "light", label: "Terang" },
            ]}
            onChange={(v) => patch({ appearance: v })}
          />
          <Select
            label="Bingkai"
            value={device.frame || "iphone"}
            options={[
              { value: "iphone", label: "iPhone" },
              { value: "android", label: "Android" },
            ]}
            onChange={(v) => patch({ frame: v })}
          />
          <Select
            label="Chat utama"
            value={device.chat_app || "whatsapp"}
            options={["whatsapp", "imessage", "line", "kakao"].map((value) => ({
              value,
              label: AU_APPS[value],
            }))}
            onChange={(v) => patch({ chat_app: v })}
          />
          <Select
            label="Chat kedua"
            value={device.secondary_chat_app || ""}
            options={[
              { value: "", label: "Tidak digunakan" },
              ...["whatsapp", "imessage", "line", "kakao"].map((value) => ({
                value,
                label: AU_APPS[value],
              })),
            ]}
            onChange={(v) => patch({ secondary_chat_app: v })}
          />
          <Field
            label="Suhu cerita"
            value={device.weather_temp || ""}
            onChange={(v) => patch({ weather_temp: v })}
          />
          <Field
            label="Cuaca cerita"
            value={device.weather_cond || ""}
            onChange={(v) => patch({ weather_cond: v })}
          />
        </div>
        <label className={s.check}>
          <input
            type="checkbox"
            checked={Boolean(device.allow_reader_name)}
            onChange={(e) => patch({ allow_reader_name: e.target.checked })}
          />
          Gunakan nama pembaca melalui {"{{reader_name}}"}
        </label>
        <MediaField
          label="Wallpaper"
          value={device.wallpapers?.[0] || ""}
          onChange={(v) =>
            patch({
              wallpapers: v ? [v, ...(device.wallpapers || []).slice(1)] : [],
            })
          }
        />
        <div className={s.grid}>
          <Field
            label="PIN cerita (4-8 angka, opsional)"
            value={device.passcode || ""}
            onChange={(v) => patch({ passcode: v })}
          />
          <Field
            label="Petunjuk PIN"
            value={device.passcode_clue || ""}
            onChange={(v) => patch({ passcode_clue: v })}
          />
        </div>
      </div>
      <div className={s.panel}>
        <h2>Susunan layar utama</h2>
        <p className={s.muted}>
          Urutan yang dipilih di sini dipakai oleh simulator dan pembaca.
        </p>
        {(["apps", "dock", "widgets"] as const).map((area) => {
          const list: string[] = home[area] || [];
          const max = area === "dock" ? 4 : area === "apps" ? 12 : 4;
          return (
            <section key={area}>
              <h3>
                {area === "apps"
                  ? "Ikon utama"
                  : area === "dock"
                    ? "Dock bawah"
                    : "Widget"}
              </h3>
              <div className={s.list}>
                {list.map((id, i) => (
                  <div className={s.row} key={id}>
                    <span>{appName(id)}</span>
                    <MoveButtons
                      index={i}
                      length={list.length}
                      name={id}
                      onMove={(to) => patchHome({ [area]: moved(list, i, to) })}
                      onDelete={() =>
                        patchHome({ [area]: list.filter((_, n) => n !== i) })
                      }
                    />
                  </div>
                ))}
              </div>
              <Select
                label={
                  "Tambah " +
                  (area === "widgets" ? "widget" : "aplikasi") +
                  " (" +
                  list.length +
                  "/" +
                  max +
                  ")"
                }
                value=""
                options={[
                  { value: "", label: "Pilih aplikasi" },
                  ...Object.entries(AU_APPS)
                    .filter(
                      ([id]) =>
                        id !== "settings" &&
                        !list.some(existing=>aliases(existing)===aliases(id)) &&
                        !(id!=="chat"&&["whatsapp","imessage","line","kakao"].includes(id)&&id===device.chat_app) &&
                        (area !== "widgets" ||
                          ["weather", "calendar", "clock", "photos"].includes(
                            id,
                          )),
                    )
                    .map(([value, label]) => ({ value, label:appName(value) })),
                ]}
                onChange={(v) =>
                  v && list.length < max && patchHome({ [area]: [...list, v], ...(area!=="widgets"?{[area==="apps"?"dock":"apps"]:(home[area==="apps"?"dock":"apps"]||[]).filter((id:string)=>aliases(id)!==aliases(v))}:{}) })
                }
              />
            </section>
          );
        })}
        {placed.size > 0 && (
          <section>
            <h3>Akses aplikasi</h3>
            <div className={s.grid}>
              {[...placed.values()].map((id) => (
                <Select
                  key={id}
                  label={"Akses " + appName(id)}
                  value={modernAppStatus(doc.phone, id)}
                  options={[
                    { value: "active", label: "Aktif" },
                    { value: "hidden", label: "Disembunyikan" },
                    { value: "locked", label: "Terkunci" },
                  ]}
                  onChange={(value) => onChange({
                    ...doc,
                    phone: withModernAppStatus(doc.phone, id, value),
                  })}
                />
              ))}
            </div>
          </section>
        )}
      </div>
    </>
  );
}
export function CastEditor({
  document: doc,
  onChange,
  onOpenCastImport,
}: {
  document: ModernDocument;
  onChange: (d: ModernDocument) => void;
  onOpenCastImport?: () => void;
}) {
  const people = characterList(doc.phone);
  const change = (list: ModernRecord[]) =>
    onChange({ ...doc, phone: replaceCharacters(doc.phone, list) });
  return (
    <div className={s.panel}>
      <div className={s.row}>
        <div>
          <h2>Karakter & kontak</h2>
          <p className={s.muted}>
            Pilih pemilik HP, lawan bicara utama, dan tokoh lainnya.
          </p>
        </div>
        <div className={s.actions}>
          {onOpenCastImport ? (
            <button
              type="button"
              className={s.button}
              onClick={onOpenCastImport}
            >
              Ambil Tokoh dari Universe / Seri Lain
            </button>
          ) : null}
          <button
            className={s.primary}
            onClick={() =>
              change([
                ...people,
                {
                  id: modernId("character"),
                  name: "Tokoh baru",
                  role: people.length ? "person" : "owner",
                },
              ])
            }
          >
            + Karakter
          </button>
        </div>
      </div>
      {!people.length && (
        <div className={s.empty}>
          Belum ada karakter. Tambahkan pemilik HP untuk mulai menulis.
        </div>
      )}
      {people.map((p, i) => (
        <div className={s.card} key={p.id}>
          <div className={s.row}>
            <strong>{p.name}</strong>
            <button
              className={s.button}
              onClick={() => change(people.filter((_, n) => n !== i))}
            >
              Hapus karakter
            </button>
          </div>
          <div className={s.grid}>
            <Field
              label="Nama karakter"
              value={p.name}
              onChange={(v) =>
                change(people.map((x, n) => (n === i ? { ...x, name: v } : x)))
              }
            />
            <Select
              label="Peran"
              value={p.role || "person"}
              options={[
                { value: "owner", label: "Pemilik HP / POV" },
                { value: "companion", label: "Lawan bicara utama" },
                { value: "person", label: "Kontak" },
                { value: "group", label: "Grup" },
              ]}
              onChange={(v) =>
                change(
                  people.map((x, n) =>
                    n === i
                      ? { ...x, role: v }
                      : ["owner", "companion"].includes(v) && x.role === v
                        ? { ...x, role: "person" }
                        : x,
                  ),
                )
              }
            />
            <Field
              label="Nama kontak / panggilan"
              value={p.contact_name || ""}
              onChange={(v) =>
                change(
                  people.map((x, n) =>
                    n === i ? { ...x, contact_name: v } : x,
                  ),
                )
              }
            />
            <Field
              label="Username"
              value={p.handle || ""}
              onChange={(v) =>
                change(
                  people.map((x, n) => (n === i ? { ...x, handle: v } : x)),
                )
              }
            />
          </div>
          <Field
            label="Bio / catatan tokoh"
            value={p.bio || ""}
            multiline
            onChange={(v) =>
              change(people.map((x, n) => (n === i ? { ...x, bio: v } : x)))
            }
          />
          <MediaField
            label="Avatar"
            value={p.avatar || ""}
            onChange={(v) =>
              change(people.map((x, n) => (n === i ? { ...x, avatar: v } : x)))
            }
          />
          {p.role === "group" && (
            <Field
              label="Anggota grup (nama, pisahkan koma)"
              value={(p.members || []).join(", ")}
              onChange={(v) =>
                change(
                  people.map((x, n) =>
                    n === i
                      ? {
                          ...x,
                          members: v
                            .split(",")
                            .map((x) => x.trim())
                            .filter(Boolean),
                        }
                      : x,
                  ),
                )
              }
            />
          )}
        </div>
      ))}
    </div>
  );
}
