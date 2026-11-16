"use client";

import { useParams } from "next/navigation";
import { ReadingView } from "@/components/reader/reading-view";

export default function LegacyReadPage() {
  const params = useParams();
  const seriesId = String(params?.seriesId || "");
  const episodeId = String(params?.episodeId || "");

  return <ReadingView seriesParam={seriesId} episodeParam={episodeId} />;
}
