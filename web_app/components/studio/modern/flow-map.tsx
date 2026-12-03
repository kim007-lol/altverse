"use client";
import React, { useState } from "react";
import type { ModernRecord } from "@/lib/modern-document";
import s from "./modern-studio.module.css";
export function FlowMap({
  scenes,
  endings,
  selected,
  onSelect,
}: {
  scenes: ModernRecord[];
  endings: ModernRecord;
  selected: string;
  onSelect: (id: string) => void;
}) {
  const [zoom, setZoom] = useState(1);
  const nodes = [
    ...scenes.map((n, i) => ({
      ...n,
      label: n.title || n.type,
      index: i,
      isEnding: false,
    })),
    ...Object.entries(endings)
      .filter(([id]) => !scenes.some((s) => s.id === id))
      .map(([id, n], i) => ({
        ...n,
        id,
        label: n.title || "Akhir",
        index: scenes.length + i,
        isEnding: true,
      })),
  ];
  const position = (id: string) => {
    const n = nodes.find((n) => n.id === id);
    return n
      ? { x: 20 + (n.index % 3) * 245, y: 20 + Math.floor(n.index / 3) * 160 }
      : null;
  };
  const height = Math.max(180, Math.ceil(nodes.length / 3) * 160 + 40);
  const width = 755;
  return (
    <>
      <div className={s.row}>
        <p className={s.muted}>
          Geser bidang untuk menelusuri alur. Ketuk adegan untuk mengedit.
        </p>
        <button
          className={s.button}
          aria-label="Perkecil peta"
          onClick={() => setZoom((z) => Math.max(0.5, z - 0.15))}
        >
          −
        </button>
        <span>{Math.round(zoom * 100)}%</span>
        <button
          className={s.button}
          aria-label="Perbesar peta"
          onClick={() => setZoom((z) => Math.min(1.6, z + 0.15))}
        >
          +
        </button>
      </div>
      <div className={s.mapViewport} tabIndex={0} aria-label="Peta alur cerita">
        <div style={{ width: width * zoom, height: height * zoom }}>
          <div
            style={{
              position: "relative",
              width,
              height,
              transform: "scale(" + zoom + ")",
              transformOrigin: "top left",
            }}
          >
            <svg
              width={width}
              height={height}
              aria-hidden="true"
              style={{ position: "absolute", inset: 0, pointerEvents: "none" }}
            >
              <defs>
                <marker
                  id="modern-arrow"
                  markerWidth="8"
                  markerHeight="8"
                  refX="7"
                  refY="4"
                  orient="auto"
                >
                  <path d="M0 0 L8 4 L0 8" fill="var(--m-accent)" />
                </marker>
              </defs>
              {scenes.flatMap((scene) => {
                const from = position(scene.id);
                if (!from) return [];
                const edges = scene.choices?.length
                  ? scene.choices.map((c: ModernRecord) => ({
                      to: c.to,
                      label: c.text,
                    }))
                  : scene.next
                    ? [{ to: scene.next, label: "" }]
                    : [];
                return edges.map((e: ModernRecord, i: number) => {
                  const to = position(e.to);
                  if (!to) return null;
                  const x1 = from.x + 105,
                    y1 = from.y + 90,
                    x2 = to.x + 105,
                    y2 = to.y;
                  return (
                    <g key={scene.id + ":" + i}>
                      <path
                        d={
                          "M" +
                          x1 +
                          " " +
                          y1 +
                          " C" +
                          x1 +
                          " " +
                          (y1 + 35) +
                          "," +
                          x2 +
                          " " +
                          (y2 - 35) +
                          "," +
                          x2 +
                          " " +
                          y2
                        }
                        fill="none"
                        stroke="var(--m-accent)"
                        strokeWidth="1.5"
                        markerEnd="url(#modern-arrow)"
                      />
                      {e.label && (
                        <text
                          x={x1 + 5}
                          y={y1 + 18 + i * 13}
                          fill="var(--m-muted)"
                          fontSize="9.5"
                        >
                          <title>{e.label}</title>
                          {e.label.length > 36 ? e.label.slice(0, 35) + "…" : e.label}
                        </text>
                      )}
                    </g>
                  );
                });
              })}
            </svg>
            {nodes.map((node) => {
              const p = position(node.id)!;
              return (
                <button
                  key={node.id}
                  className={s.mapNode}
                  aria-pressed={selected === node.id}
                  title={
                    node.choices?.length
                      ? `${node.label}: ${node.choices
                          .map((c: ModernRecord, idx: number) => `${idx + 1}. ${c.text || "..."}`)
                          .join(" | ")}`
                      : node.label
                  }
                  style={{ left: p.x, top: p.y }}
                  onClick={() => !node.isEnding && onSelect(node.id)}
                >
                  <small>
                    {node.isEnding
                      ? "AKHIR CERITA"
                      : "ADEGAN " + (node.index + 1)}
                  </small>
                  <strong>{node.label}</strong>
                  <span>
                    {node.choices?.length
                      ? node.choices.length + " pilihan"
                      : node.next
                        ? "Berlanjut"
                        : "Selesai"}
                  </span>
                </button>
              );
            })}
          </div>
        </div>
      </div>
    </>
  );
}
