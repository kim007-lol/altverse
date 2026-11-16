"use client";

import { useParams } from "next/navigation";
import { ReadingView } from "@/components/reader/reading-view";

export default function SeriesEpisodePage() {
  const params = useParams();
  const id = String(params?.id || "");
  const episode = String(params?.episode || "");

  return <ReadingView seriesParam={id} episodeParam={episode} />;
}

