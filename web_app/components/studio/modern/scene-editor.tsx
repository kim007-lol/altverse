"use client";
import React from "react";
import { AU_APPS } from "@/lib/au-schema";
import {
  addScene,
  characterList,
  modernClone,
  modernId,
  removeScene,
  updateScene,
  type ModernDocument,
  type ModernRecord,
} from "@/lib/modern-document";
import {
  Field,
  Select,
  MediaField,
  MoveButtons,
  moved,
  LinesEditor,
} from "./fields";
import s from "./modern-studio.module.css";
import { FlowMap } from "./flow-map";
import { modernIssues } from "@/lib/modern-feedback";
import { modernAuthorSceneTypes as sceneTypes } from "@/lib/modern-scene-types";
export { modernAuthorSceneTypes as sceneTypes } from "@/lib/modern-scene-types";
function sceneChipSummary(sc: ModernRecord): string {
  switch (sc.type) {
    case "chat":
      return `${(sc.messages || []).length} pesan`;
    case "choice":
    case "reply_choices":
      return `${(sc.choices || []).length} pilihan`;
    case "call":
    case "incoming_call":
    case "facetime":
      return sc.transcript || sc.audio_url || sc.video_url || sc.text
        ? "transkrip/media"
        : "belum diisi";
    case "note_unlock":
      return sc.passcode || sc.unlock_code ? "terkunci PIN" : "catatan";
    case "write_note":
    case "post_on_x":
    case "mail":
      return sc.note_text || sc.post_text || sc.text || sc.mail?.body
        ? "terisi"
        : "belum diisi";
    case "photo":
    case "image":
    case "send_photo":
    case "open_instagram":
      return sc.photo || sc.image_url ? "ada foto" : "belum ada foto";
    case "ending":
    case "blackout":
      return "penutup";
    default:
      return sc.text || sc.caption ? "terisi" : "belum diisi";
  }
}

export function SceneEditor({
  document: doc,
  onChange,
  selected,
  onSelect,
}: {
  document: ModernDocument;
  onChange: (d: ModernDocument) => void;
  selected: string;
  onSelect: (id: string) => void;
}) {
  const scenes: ModernRecord[] = doc.script.flow.scenes;
  const scene = scenes.find((s) => s.id === selected) || scenes[0];
  const people = characterList(doc.phone);
  const unreachableBySceneId = new Map(
    modernIssues(doc, true)
      .filter((i) => i.path.endsWith(".unreachable") && i.sceneId)
      .map((i) => [i.sceneId as string, i.message]),
  );
  const patch = (v: ModernRecord) =>
    scene && onChange(updateScene(doc, scene.id, v));
  const targets = [
    { value: "", label: "Selesai setelah adegan ini" },
    ...scenes.map((sc, i) => ({
      value: sc.id,
      label:
        i +
        1 +
        ". " +
        (sc.title ||
          sceneTypes.find((t) => t.value === sc.type)?.label ||
          sc.type),
    })),
    ...Object.entries(doc.script.flow.endings || {})
      .filter(([id]) => !scenes.some((sc) => sc.id === id))
      .map(([id, e]: [string, any]) => ({
        value: id,
        label: "Akhir: " + (e.title || id),
      })),
  ];
  const targetLabel = (id: string) =>
    targets.find((target) => target.value === id)?.label || "Tujuan belum dipilih";
  const add = (type: string) => {
    const next = addScene(doc, type);
    onChange(next);
    onSelect(next.script.flow.scenes.at(-1).id);
  };
  return (
    <>
      <div className={s.panel}>
        <div className={s.row}>
          <div>
            <h2>Tulis cerita</h2>
            <p className={s.muted}>
              Satu adegan dapat berisi banyak pesan. Sambungkan pilihan ke
              adegan yang ingin dibaca berikutnya.
            </p>
          </div>
          <button className={s.primary} onClick={() => add("chat")}>
            + Adegan
          </button>
        </div>
        <div className={s.sceneRail}>
          {scenes.map((sc, i) => (
            <button
              key={sc.id}
              className={s.sceneChip}
              aria-pressed={scene?.id === sc.id}
              onClick={() => onSelect(sc.id)}
            >
              <small>
                ADEGAN {String(i + 1).padStart(2, "0")} /{" "}
                {sceneTypes.find((t) => t.value === sc.type)?.label || sc.type}
              </small>
              {sc.title || "Tanpa judul"}
              <span className={s.muted}>
                {" "}
                · {sceneChipSummary(sc)}
              </span>
            </button>
          ))}
        </div>
        {!scene ? (
          <div className={s.empty}>
            Mulai dengan percakapan pertama.
            <br />
            <button className={s.primary} onClick={() => add("chat")}>
              Tulis adegan pertama
            </button>
          </div>
        ) : (
          <>
            <div className={s.row}>
              <h3>{scene.title || "Adegan " + (scenes.indexOf(scene) + 1)}</h3>
              <MoveButtons
                index={scenes.indexOf(scene)}
                length={scenes.length}
                name="adegan"
                onMove={(to) =>
                  onChange({
                    ...doc,
                    script: {
                      ...doc.script,
                      flow: {
                        ...doc.script.flow,
                        scenes: moved(scenes, scenes.indexOf(scene), to),
                      },
                    },
                  })
                }
                onDelete={() => {
                  const next = removeScene(doc, scene.id);
                  onChange(next);
                  onSelect(next.script.flow.scenes[0]?.id || "");
                }}
              />
              <button
                className={s.button}
                onClick={() => {
                  const copy = { ...modernClone(scene), id: modernId() };
                  const next = [...scenes];
                  next.splice(scenes.indexOf(scene) + 1, 0, copy);
                  onChange({
                    ...doc,
                    script: {
                      ...doc.script,
                      flow: { ...doc.script.flow, scenes: next },
                    },
                  });
                  onSelect(copy.id);
                }}
              >
                Duplikat
              </button>
            </div>
            <div className={s.grid}>
              <Field
                label="Judul adegan"
                value={scene.title}
                onChange={(v) => patch({ title: v })}
              />
              <Select
                label="Jenis adegan"
                value={scene.type}
                options={sceneTypes}
                onChange={(v) => patch({ type: v })}
              />
              <Select
                label="Lawan bicara / grup"
                value={scene.contact || ""}
                options={[
                  { value: "", label: "Pilih kontak" },
                  ...people.map((p) => ({ value: p.id, label: p.name })),
                ]}
                onChange={(v) => patch({ contact: v })}
              />
              <Select
                label="Aplikasi adegan"
                value={scene.app || "chat"}
                options={Object.entries(AU_APPS).map(([value, label]) => ({
                  value,
                  label: value === "chat" ? "Chat Utama (otomatis)" : label,
                }))}
                onChange={(v) => patch({ app: v })}
              />
            </div>
            {scene.type === "chat" ? (
              <LinesEditor
                lines={scene.messages || []}
                onChange={(messages) => patch({ messages })}
                people={people}
              />
            ) : (
              <Field
                label={
                  ["choice", "reply_choices"].includes(scene.type)
                    ? "Pertanyaan kepada pembaca"
                    : "Isi adegan"
                }
                value={scene.text || ""}
                onChange={(v) => patch({ text: v })}
                multiline
              />
            )}
            {["choice", "reply_choices"].includes(scene.type) && (
              <section>
                <div className={s.row}>
                  <h3>Pilihan dan akibatnya</h3>
                  <button
                    className={s.button}
                    onClick={() =>
                      patch({
                        choices: [
                          ...(scene.choices || []),
                          {
                            text: "",
                            to:
                              scene.next ||
                              scenes.find((sc) => sc.id !== scene.id)?.id ||
                              scene.id,
                            point: 0,
                            responses: [],
                          },
                        ],
                      })
                    }
                  >
                    + Pilihan
                  </button>
                </div>
                {(scene.choices || []).map(
                  (choice: ModernRecord, i: number) => (
                    <div className={s.card} key={i}>
                      <div className={s.row}>
                        <strong>Pilihan {i + 1}</strong>
                        <button
                          className={s.button}
                          onClick={() => {
                            const id = modernId();
                            const added = {
                              id,
                              type: "chat",
                              title: "Lanjutan " + (i + 1),
                              contact: scene.contact,
                              messages: [],
                              next: choice.to,
                            };
                            const next = updateScene(doc, scene.id, {
                              choices: scene.choices.map(
                                (c: ModernRecord, n: number) =>
                                  n === i ? { ...c, to: id } : c,
                              ),
                            });
                            next.script.flow.scenes = [
                              ...next.script.flow.scenes,
                              added,
                            ];
                            onChange(next);
                            onSelect(id);
                          }}
                        >
                          Tulis lanjutan pilihan ini
                        </button>
                        <button
                          className={s.button}
                          onClick={() =>
                            patch({
                              choices: scene.choices.filter(
                                (_: any, n: number) => n !== i,
                              ),
                            })
                          }
                        >
                          Hapus pilihan
                        </button>
                      </div>
                      <Field
                        label="Teks pilihan"
                        value={choice.text}
                        onChange={(v) =>
                          patch({
                            choices: scene.choices.map(
                              (c: ModernRecord, n: number) =>
                                n === i ? { ...c, text: v } : c,
                            ),
                          })
                        }
                      />
                      <div className={s.grid}>
                        <Select
                          label="Tujuan pilihan"
                          value={choice.to}
                          options={targets.filter((t) => t.value)}
                          onChange={(v) =>
                            patch({
                              choices: scene.choices.map(
                                (c: ModernRecord, n: number) =>
                                  n === i ? { ...c, to: v } : c,
                              ),
                            })
                          }
                        />
                        <Field
                          label="Perubahan poin"
                          value={choice.point || 0}
                          type="number"
                          onChange={(v) =>
                            patch({
                              choices: scene.choices.map(
                                (c: ModernRecord, n: number) =>
                                  n === i ? { ...c, point: Number(v) } : c,
                              ),
                            })
                          }
                        />
                      </div>
                      <LinesEditor
                        label="Balasan setelah memilih"
                        people={people}
                        lines={choice.responses || []}
                        onChange={(v) =>
                          patch({
                            choices: scene.choices.map(
                              (c: ModernRecord, n: number) =>
                                n === i ? { ...c, responses: v } : c,
                            ),
                          })
                        }
                      />
                    </div>
                  ),
                )}
              </section>
            )}
            {["photo", "image", "send_photo", "open_instagram"].includes(
              scene.type,
            ) && (
              <MediaField
                label={
                  scene.type === "send_photo"
                    ? "Foto yang harus dikirim"
                    : "Foto adegan"
                }
                value={scene.photo || scene.image_url || ""}
                onChange={(v) => patch({ photo: v })}
              />
            )}
            {["call", "incoming_call", "facetime", "youtube"].includes(
              scene.type,
            ) && (
              <>
                <MediaField
                  label={
                    scene.type === "facetime"
                      ? "Video panggilan"
                      : "Audio / media adegan"
                  }
                  value={
                    scene.type === "facetime"
                      ? scene.video_url || ""
                      : scene.audio_url || ""
                  }
                  kind={scene.type === "facetime" ? "video" : "audio"}
                  onChange={(v) =>
                    patch(
                      scene.type === "facetime"
                        ? { video_url: v }
                        : { audio_url: v },
                    )
                  }
                />
                <Field
                  label="Transkrip / balasan bila panggilan ditolak"
                  multiline
                  value={scene.transcript || ""}
                  onChange={(v) => patch({ transcript: v })}
                />
              </>
            )}
            {scene.type === "mail" && (
              <div className={s.card}>
                <Select
                  label="Aksi email"
                  value={scene.mail?.direction || "receive"}
                  options={[
                    { value: "receive", label: "Baca email masuk" },
                    { value: "send", label: "Tulis dan kirim dalam cerita" },
                  ]}
                  onChange={(v) =>
                    patch({ mail: { ...scene.mail, direction: v } })
                  }
                />
                {["from", "to", "subject", "body"].map((f) => (
                  <Field
                    key={f}
                    label={
                      {
                        from: "Dari",
                        to: "Kepada",
                        subject: "Subjek",
                        body: "Isi email",
                      }[f] || f
                    }
                    value={scene.mail?.[f] || ""}
                    multiline={f === "body"}
                    onChange={(v) => patch({ mail: { ...scene.mail, [f]: v } })}
                  />
                ))}
              </div>
            )}
            {["write_note", "note_unlock"].includes(scene.type) && (
              <>
                <Field
                  label="ID catatan"
                  value={scene.note_id || ""}
                  onChange={(v) => patch({ note_id: v })}
                />
                <Field
                  label="Isi catatan"
                  multiline
                  value={scene.note_text || ""}
                  onChange={(v) => patch({ note_text: v })}
                />
                {scene.type === "note_unlock" && (
                  <Field
                    label="Kata pembuka catatan (berbeda dari PIN ponsel)"
                    value={scene.passcode || scene.unlock_code || ""}
                    onChange={(v) => patch({ passcode: v })}
                  />
                )}
              </>
            )}
            {scene.type === "post_on_x" && (
              <Field
                label="Isi awal post"
                multiline
                value={scene.post_text || ""}
                onChange={(v) => patch({ post_text: v })}
              />
            )}
            {["ending", "blackout"].includes(scene.type) ? (
              <>
                <p
                  role="note"
                  style={{
                    padding: "10px 12px",
                    borderRadius: 10,
                    background: "rgba(245, 158, 11, 0.12)",
                    border: "1px solid rgba(245, 158, 11, 0.35)",
                    fontSize: 12,
                    lineHeight: 1.5,
                  }}
                >
                  {scene.type === "blackout"
                    ? "Layar padam (blackout) langsung mengakhiri episode. Adegan yang ditaruh setelahnya tidak akan tampil kecuali disambungkan dari cabang pilihan lain."
                    : "Adegan akhir cerita langsung mengakhiri episode. Adegan yang ditaruh setelahnya tidak akan tampil kecuali disambungkan dari cabang pilihan lain."}
                </p>
                <Field
                  label="Nama akhir cerita"
                  value={scene.title || doc.script.flow.endings?.[scene.id]?.title || ""}
                  onChange={(v) => patch({ title: v })}
                />
                <Select
                  label="Tampilan akhir"
                  value={
                    scene.presentation || doc.script.flow.endings?.[scene.id]?.presentation ||
                    "message"
                  }
                  options={[
                    { value: "message", label: "Pesan" },
                    { value: "note", label: "Catatan" },
                    { value: "instagram", label: "Instagram" },
                  ]}
                  onChange={(v) => patch({ presentation: v })}
                />
              </>
            ) : (
              <Select
                label="Adegan berikutnya"
                value={scene.next || ""}
                options={targets}
                onChange={(v) => patch({ next: v })}
              />
            )}
            <details>
              <summary className={s.muted}>Suasana sebelum adegan</summary>
              <Field
                label="Teks transisi"
                value={scene.atmosphere?.transition_text || ""}
                onChange={(v) =>
                  patch({
                    atmosphere: { ...scene.atmosphere, transition_text: v },
                  })
                }
              />
              <Field
                label="Efek suara / URL audio"
                value={scene.atmosphere?.sound_effect || ""}
                onChange={(v) =>
                  patch({
                    atmosphere: { ...scene.atmosphere, sound_effect: v },
                  })
                }
              />
            </details>
          </>
        )}
      </div>
      <div className={s.panel}>
        <h2>Peta cerita</h2>
        <Select
          label="Adegan pembuka"
          value={doc.script.flow.start}
          options={targets.filter(
            (t) => t.value && scenes.some((sc) => sc.id === t.value),
          )}
          onChange={(v) =>
            onChange({
              ...doc,
              script: { ...doc.script, flow: { ...doc.script.flow, start: v } },
            })
          }
        />
        <FlowMap
          scenes={scenes}
          endings={doc.script.flow.endings || {}}
          selected={scene?.id || ""}
          onSelect={onSelect}
        />
        <div className={s.graph}>
          {scenes.map((sc, i) => {
            const orphanReason = unreachableBySceneId.get(sc.id);
            const isTerminal = ["ending", "blackout"].includes(sc.type);
            return (
              <div key={sc.id}>
                <button onClick={() => onSelect(sc.id)}>
                  {i + 1}. {sc.title || sc.type}
                </button>
                {sc.choices?.length ? (
                  sc.choices.map((c: ModernRecord, n: number) => (
                    <div key={n}>
                      {" "}
                      ↳ {c.text || "Pilihan kosong"} →{" "}
                      {c.to ? targetLabel(c.to) : "Tujuan belum dipilih"}{" "}
                      ({Number(c.point || 0)} poin)
                    </div>
                  ))
                ) : (
                  <span>
                    {" "}
                    →{" "}
                    {isTerminal
                      ? "Selesai (penutup)"
                      : sc.next
                        ? targetLabel(sc.next)
                        : "Selesai"}
                  </span>
                )}
                {orphanReason && (
                  <div
                    role="alert"
                    style={{ color: "#f59e0b", fontSize: 11, marginTop: 2 }}
                  >
                    ⚠ {orphanReason}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      </div>
      <div className={s.panel}>
        <div className={s.row}>
          <h2>Akhir cerita</h2>
          <button
            className={s.button}
            onClick={() => {
              const id = modernId("ending");
              onChange({
                ...doc,
                script: {
                  ...doc.script,
                  flow: {
                    ...doc.script.flow,
                    endings: {
                      ...doc.script.flow.endings,
                      [id]: {
                        title: "Akhir baru",
                        summary: "",
                        presentation: "message",
                      },
                    },
                  },
                },
              });
            }}
          >
            + Akhir
          </button>
        </div>
        <p className={s.muted}>
          Pilihan dapat menuju akhir secara langsung. Rentang poin dipakai
          ketika alur selesai tanpa tujuan akhir khusus.
        </p>
        <div className={s.grid}>
          <Field
            label="Ambang poin akhir (opsional)"
            type="number"
            value={doc.script.flow.ending_threshold || 0}
            onChange={(v) =>
              onChange({
                ...doc,
                script: {
                  ...doc.script,
                  flow: { ...doc.script.flow, ending_threshold: Number(v) },
                },
              })
            }
          />
          <label className={s.check}>
            <input
              type="checkbox"
              checked={Boolean(doc.script.flow.single_ending)}
              onChange={(e) =>
                onChange({
                  ...doc,
                  script: {
                    ...doc.script,
                    flow: {
                      ...doc.script.flow,
                      single_ending: e.target.checked,
                    },
                  },
                })
              }
            />
            Satu akhir untuk semua jalur tanpa tujuan khusus
          </label>
        </div>
        <p className={s.muted}>
          Tujuan pilihan selalu diutamakan. Tanpa rentang poin, ambang memilih
          akhir pertama berdasarkan ID saat tercapai dan akhir terakhir saat
          belum tercapai.
        </p>
        {Object.entries(doc.script.flow.endings || {}).map(([id, raw]) => {
          const ending = raw as ModernRecord;
          const set = (patch: ModernRecord) =>
            onChange({
              ...doc,
              script: {
                ...doc.script,
                flow: {
                  ...doc.script.flow,
                  endings: {
                    ...doc.script.flow.endings,
                    [id]: { ...ending, ...patch },
                  },
                },
              },
            });
          return (
            <div className={s.card} key={id}>
              <Field
                label="Nama akhir"
                value={ending.title}
                onChange={(v) => set({ title: v })}
              />
              <Field
                label="Isi akhir"
                multiline
                value={ending.summary}
                onChange={(v) => set({ summary: v })}
              />
              <Select
                label="Presentasi akhir"
                value={ending.presentation || "message"}
                options={[
                  { value: "message", label: "Pesan" },
                  { value: "note", label: "Catatan" },
                  { value: "instagram", label: "Instagram" },
                ]}
                onChange={(v) => set({ presentation: v })}
              />
              <Field
                label="Tokoh / aplikasi tujuan"
                value={ending.target || ""}
                onChange={(v) => set({ target: v })}
              />
              <div className={s.grid}>
                <Field
                  label="Poin minimum (opsional)"
                  value={ending.min_points ?? ""}
                  type="number"
                  onChange={(v) =>
                    set({ min_points: v === "" ? undefined : Number(v) })
                  }
                />
                <Field
                  label="Poin maksimum (opsional)"
                  value={ending.max_points ?? ""}
                  type="number"
                  onChange={(v) =>
                    set({ max_points: v === "" ? undefined : Number(v) })
                  }
                />
              </div>
              <button
                className={s.button}
                onClick={() => {
                  const endings = { ...doc.script.flow.endings };
                  delete endings[id];
                  onChange({
                    ...doc,
                    script: {
                      ...doc.script,
                      flow: { ...doc.script.flow, endings },
                    },
                  });
                }}
              >
                Hapus akhir
              </button>
            </div>
          );
        })}
      </div>
    </>
  );
}
