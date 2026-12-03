"use client";
import React, { useState } from "react";
import { AU_APPS } from "@/lib/au-schema";
import { modernId, record, type ModernRecord } from "@/lib/modern-document";
import {
  Field,
  Select,
  MediaField,
  MoveButtons,
  moved,
  LinesEditor,
} from "./fields";
import s from "./modern-studio.module.css";
const labels: Record<string, string> = {
  title: "Judul",
  transcript: "Transkrip",
  body: "Isi",
  text: "Teks",
  name: "Nama",
  handle: "Username",
  bio: "Bio",
  caption: "Caption",
  username: "Username",
  sender: "Pengirim",
  from: "Dari",
  to: "Kepada",
  subject: "Subjek",
  date: "Tanggal",
  time: "Waktu",
  address: "Alamat fiktif",
  description: "Keterangan",
  artist: "Artis",
  duration: "Durasi",
  label: "Label",
  url: "Tautan",
  summary: "Ringkasan",
  condition: "Kondisi",
  city: "Kota",
  temperature: "Suhu",
  image_url: "Gambar",
  audio_url: "Audio",
  video_url: "Video",
  locked: "Terkunci",
  passcode: "Kata pembuka",
  avatar: "Avatar",
  direction: "Arah email",
  unread: "Belum dibaca",
  all_day: "Sepanjang hari",
  category: "Kategori",
  type: "Jenis",
  source: "Sumber",
  note: "Catatan pribadi",
  low: "Terendah",
  high: "Tertinggi",
  feels_like: "Terasa seperti",
  humidity: "Kelembapan (%)",
  wind: "Angin (km/j)",
  uv: "Indeks UV",
  sunrise: "Matahari terbit",
  sunset: "Matahari terbenam",
  precipitation: "Peluang hujan (%)",
  status: "Status",
  members: "Anggota",
  location: "Lokasi",
};
const structures: Record<
  string,
  { path: string; name: string; fields: string[] }[]
> = {
  notes: [
    {
      path: "",
      name: "Catatan",
      fields: ["title", "body", "locked", "passcode"],
    },
  ],
  mail: [
    {
      path: "",
      name: "Email",
      fields: ["from", "to", "subject", "body", "direction", "unread", "date"],
    },
  ],
  social: [
    {
      path: "posts",
      name: "Post",
      fields: ["name", "handle", "text", "image_url", "date"],
    },
    {
      path: "profiles",
      name: "Profil",
      fields: ["name", "handle", "bio", "avatar"],
    },
  ],
  instagram: [
    {
      path: "posts",
      name: "Postingan",
      fields: ["username", "caption", "image_url", "location"],
    },
    {
      path: "stories",
      name: "Story",
      fields: ["name", "image_url", "caption"],
    },
    { path: "reels", name: "Reel", fields: ["name", "video_url", "caption"] },
  ],
  maps: [
    {
      path: "places",
      name: "Tempat",
      fields: ["name", "address", "description", "image_url"],
    },
    { path: "recents", name: "Riwayat lokasi", fields: ["name", "address"] },
  ],
  clock: [
    { path: "alarms", name: "Alarm", fields: ["time", "label"] },
    { path: "world_clocks", name: "Jam dunia", fields: ["city", "time"] },
  ],
  journal: [
    {
      path: "entries",
      name: "Catatan harian",
      fields: ["title", "date", "body", "image_url"],
    },
  ],
  voice: [
    {
      path: "memos",
      name: "Memo suara",
      fields: ["title", "audio_url", "transcript", "duration", "date"],
    },
  ],
  music: [
    {
      path: "tracks",
      name: "Lagu",
      fields: ["title", "artist", "audio_url", "image_url", "duration"],
    },
  ],
  phone: [
    {
      path: "calls",
      name: "Riwayat panggilan",
      fields: ["name", "time", "status", "duration"],
    },
  ],
  browser: [
    {
      path: "articles",
      name: "Artikel",
      fields: [
        "title",
        "summary",
        "category",
        "type",
        "source",
        "date",
        "body",
        "note",
        "url",
        "image_url",
      ],
    },
  ],
  calendar: [
    {
      path: "events",
      name: "Acara",
      fields: ["title", "date", "time", "all_day", "description"],
    },
  ],
  weather: [
    {
      path: "hourly",
      name: "Cuaca per jam",
      fields: ["time", "condition", "temperature", "precipitation"],
    },
    {
      path: "daily",
      name: "Prakiraan harian",
      fields: ["date", "condition", "low", "high", "temperature"],
    },
  ],
  youtube: [
    {
      path: "videos",
      name: "Video",
      fields: ["title", "name", "video_url", "description"],
    },
  ],
  tiktok: [
    { path: "posts", name: "Video", fields: ["name", "video_url", "caption"] },
  ],
  shopee: [
    {
      path: "orders",
      name: "Paket fiktif",
      fields: ["title", "status", "description", "image_url"],
    },
  ],
  wallet: [
    {
      path: "items",
      name: "Catatan poin fiksi",
      fields: ["title", "description"],
    },
  ],
  bank: [
    { path: "items", name: "Catatan fiksi", fields: ["title", "description"] },
  ],
  facetime: [
    {
      path: "calls",
      name: "Panggilan video",
      fields: ["name", "video_url", "description"],
    },
  ],
};
function ItemFields({
  item,
  fields,
  onChange,
}: {
  item: ModernRecord;
  fields: string[];
  onChange: (v: ModernRecord) => void;
}) {
  return (
    <div className={s.grid}>
      {fields.map((f) =>
        ["locked", "unread", "all_day"].includes(f) ? (
          <label className={s.check} key={f}>
            <input
              type="checkbox"
              checked={Boolean(item[f])}
              onChange={(e) => onChange({ ...item, [f]: e.target.checked })}
            />
            {labels[f]}
          </label>
        ) : ["image_url", "avatar", "audio_url", "video_url"].includes(f) ? (
          <MediaField
            key={f}
            label={labels[f]}
            value={item[f] || ""}
            kind={
              f === "audio_url"
                ? "audio"
                : f === "video_url"
                  ? "video"
                  : "image"
            }
            onChange={(v) => onChange({ ...item, [f]: v })}
          />
        ) : (
          <Field
            key={f}
            label={labels[f] || f}
            value={item[f] ?? ""}
            multiline={[
              "body",
              "text",
              "bio",
              "description",
              "summary",
            ].includes(f)}
            onChange={(v) => onChange({ ...item, [f]: v })}
          />
        ),
      )}
    </div>
  );
}
function Collection({
  items,
  onChange,
  name,
  fields,
}: {
  items: ModernRecord[];
  onChange: (v: ModernRecord[]) => void;
  name: string;
  fields: string[];
}) {
  return (
    <section>
      <div className={s.row}>
        <h3>
          {name} ({items.length})
        </h3>
        <button
          className={s.button}
          onClick={() => onChange([...items, { id: modernId("item") }])}
        >
          + {name}
        </button>
      </div>
      {items.map((raw, i) => {
        const item = typeof raw === "string" ? { text: raw, url: raw } : raw;
        return (
          <div className={s.card} key={item.id || i}>
            <div className={s.row}>
              <strong>{item.title || item.name || name + " " + (i + 1)}</strong>
              <MoveButtons
                index={i}
                length={items.length}
                name={name + " " + (i + 1)}
                onMove={(to) => onChange(moved(items, i, to))}
                onDelete={() => onChange(items.filter((_, n) => n !== i))}
              />
            </div>
            <ItemFields
              item={item}
              fields={fields}
              onChange={(v) => onChange(items.map((x, n) => (n === i ? v : x)))}
            />
          </div>
        );
      })}
    </section>
  );
}
export function AppEditor({
  phone,
  onChange,
  people,
}: {
  phone: ModernRecord;
  onChange: (p: ModernRecord) => void;
  people: ModernRecord[];
}) {
  const [app, setApp] = useState("chat");
  const [thread, setThread] = useState("today");
  const apps = record(phone.apps);
  const raw = apps[app];
  const value = record(raw);
  const patch = (p: ModernRecord) =>
    onChange({ ...phone, apps: { ...apps, [app]: { ...value, ...p } } });
  const status = phone.app_status?.[app] || "active";
  return (
    <div className={s.panel}>
      <h2>Isi ponsel</h2>
      <p className={s.muted}>
        Aplikasi menyimpan jejak kehidupan tokoh. Mengubah tampilan ikon tidak
        menghapus isinya.
      </p>
      <Select
        label="Aplikasi yang diedit"
        value={app}
        onChange={setApp}
        options={Object.entries(AU_APPS)
          .filter(([id]) => id !== "settings")
          .map(([value, label]) => ({ value, label }))}
      />
      <Select
        label="Akses aplikasi"
        value={status}
        onChange={(v) =>
          onChange({ ...phone, app_status: { ...phone.app_status, [app]: v } })
        }
        options={[
          { value: "active", label: "Aktif" },
          { value: "locked", label: "Kunci PIN" },
          { value: "hidden", label: "Sembunyikan" },
        ]}
      />
      {["chat", "whatsapp", "imessage", "line", "kakao"].includes(app) ? (
        <>
          <Select
            label="Percakapan"
            value={thread}
            onChange={setThread}
            options={[
              { value: "today", label: "Percakapan hari ini" },
              { value: "history", label: "Riwayat lama" },
              ...people.map((p) => ({ value: p.id, label: p.name })),
            ]}
          />
          <LinesEditor
            label="Pesan arsip"
            people={people}
            lines={
              ["today", "history"].includes(thread)
                ? value[thread] || []
                : value.conversations?.[thread] || []
            }
            onChange={(v) =>
              patch(
                ["today", "history"].includes(thread)
                  ? { [thread]: v }
                  : { conversations: { ...value.conversations, [thread]: v } },
              )
            }
          />
        </>
      ) : app === "photos" ? (
        <>
          <button
            className={s.button}
            onClick={() =>
              patch({
                sections: [
                  ...(value.sections || []),
                  { id: modernId("album"), title: "Album baru", photos: [] },
                ],
              })
            }
          >
            + Album
          </button>
          {(value.sections || []).map((album: ModernRecord, i: number) => (
            <div className={s.card} key={album.id || i}>
              <Field
                label="Nama album"
                value={album.title}
                onChange={(v) =>
                  patch({
                    sections: value.sections.map(
                      (a: ModernRecord, n: number) =>
                        n === i ? { ...a, title: v } : a,
                    ),
                  })
                }
              />
              <Collection
                name="Foto"
                fields={["title", "image_url", "caption"]}
                items={album.photos || album.items || []}
                onChange={(photos) =>
                  patch({
                    sections: value.sections.map(
                      (a: ModernRecord, n: number) =>
                        n === i ? { ...a, photos } : a,
                    ),
                  })
                }
              />
            </div>
          ))}
        </>
      ) : app === "camera" ? (
        <ItemFields
          item={{
            ...value,
            image_url: value.photo,
            video_url: value.video_asset,
          }}
          fields={["image_url", "video_url"]}
          onChange={(v) =>
            patch({ ...v, photo: v.image_url, video_asset: v.video_url })
          }
        />
      ) : (
        <>
          {app === "weather" && (
            <ItemFields
              item={value}
              fields={[
                "city",
                "condition",
                "temperature",
                "feels_like",
                "humidity",
                "wind",
                "uv",
                "high",
                "low",
                "sunrise",
                "sunset",
                "summary",
                "precipitation",
              ]}
              onChange={(v) =>
                patch({
                  ...v,
                  ...Object.fromEntries(
                    [
                      "temperature",
                      "feels_like",
                      "humidity",
                      "wind",
                      "uv",
                      "high",
                      "low",
                      "precipitation",
                    ].map((k) => [k, Number(v[k]) || 0]),
                  ),
                })
              }
            />
          )}
          {app === "browser" && (
            <Field
              label="Pencarian terakhir, satu per baris"
              value={(value.searches || []).join("\n")}
              multiline
              onChange={(v) =>
                patch({ searches: v.split("\n").filter(Boolean) })
              }
            />
          )}
          {app === "calendar" && (
            <div className={s.grid}>
              <Field
                label="Tahun kalender"
                type="number"
                value={value.year || 2026}
                onChange={(v) => patch({ year: Number(v) })}
              />
              <Field
                label="Bulan kalender (1-12)"
                type="number"
                min={1}
                max={12}
                value={value.month || 11}
                onChange={(v) => patch({ month: Number(v) })}
              />
            </div>
          )}
          {app === "instagram" && (
            <ItemFields
              item={value}
              fields={["username", "name", "bio", "avatar"]}
              onChange={patch}
            />
          )}
          {["bank", "wallet"].includes(app) && (
            <p className={s.notice}>
              Catatan dan poin dunia fiksi. Jangan gunakan nomor rekening, QR
              pembayaran, atau bukti transfer nyata.
            </p>
          )}
          {(
            structures[app] || [
              {
                path: "items",
                name: "Konten",
                fields: ["title", "body", "image_url"],
              },
            ]
          ).map((c) => (
            <Collection
              key={c.path}
              name={c.name}
              fields={c.fields}
              items={(c.path ? value[c.path] : app === "mail" && !Array.isArray(raw) ? value.messages : raw) || []}
              onChange={(items) =>
                c.path
                  ? patch({ [c.path]: items })
                  : onChange({ ...phone, apps: { ...apps, [app]: app === "mail" && raw && !Array.isArray(raw) ? {...value,messages:items} : items } })
              }
            />
          ))}
        </>
      )}
    </div>
  );
}
