"use client";

import React from "react";
import type { ClassicAspectRatio } from "@/lib/classic-render-engine";
import type { ClassicEmojiStyle } from "@/lib/classic-emoji";
import type {
  ClassicCastMember,
  ClassicPanelDocJson,
} from "@/lib/classic-studio-logic";
import { ClassicChatSlideCanvas } from "./ClassicChatSlideCanvas";
import { ClassicDatingSlideCanvas } from "./ClassicDatingSlideCanvas";
import { ClassicEditorialSlideCanvas } from "./ClassicEditorialSlideCanvas";
import { ClassicFase6SlideCanvas } from "./ClassicFase6SlideCanvas";
import { ClassicImageSlideCanvas } from "./ClassicImageSlideCanvas";
import { ClassicPostSlideCanvas } from "./ClassicPostSlideCanvas";
import { ClassicSearchSlideCanvas } from "./ClassicSearchSlideCanvas";
import { defaultModeForFase6Skin } from "@/lib/classic-fase6-logic";

export interface ClassicSlideCanvasProps {
  mode: string;
  skin: string;
  theme?: "light" | "dark";
  aspectRatio?: ClassicAspectRatio;
  watermarkText?: string;
  slideNumber?: number;
  cast: ClassicCastMember[];
  docJson: ClassicPanelDocJson;
  defaultWaWallpaperUrl?: string;
  defaultEmojiStyle?: ClassicEmojiStyle;
  canvasRef?: React.Ref<HTMLDivElement>;
  scale?: number;
  onMessageSelect?: (index: number) => void;
  onContentFit?: (scale: number) => void;
}

const POST_SKIN_SET = new Set([
  "twitter",
  "twitter_x",
  "threads_post",
  "instagram",
  "ig_post",
  "facebook",
  "tiktok_post",
  "x_home",
]);

const DATING_SKIN_SET = new Set(["bumble_swipe", "bumble_match"]);
const SEARCH_SKIN_SET = new Set(["google_search"]);

const NARRATION_SKIN_SET = new Set([
  "light",
  "notes_light",
  "dark",
  "notes_dark",
  "sticky_yellow",
  "paper",
  "novel_paper",
  "ruled_paper",
  "kraft_paper",
  "crumpled_paper",
  "creative_bg",
  "photo_canvas",
]);

const CALL_SKIN_SET = new Set([
  "ios_audio",
  "ios_video",
  "group_facetime",
  "group_call",
  "discord_call",
]);

const IMAGE_SKIN_SET = new Set([
  "upload_image",
  "photo_collage",
  "collage",
  "cover_title",
  "cover",
]);

export const ClassicSlideCanvas: React.FC<ClassicSlideCanvasProps> = (
  props,
) => {
  const normalizedMode = (props.mode || "chat").trim().toLowerCase();
  const normalizedSkin = (props.skin || "").trim().toLowerCase();

  if (normalizedMode === "dating" || DATING_SKIN_SET.has(normalizedSkin)) {
    return (
      <ClassicDatingSlideCanvas
        skin={props.skin}
        theme={props.theme}
        aspectRatio={props.aspectRatio}
        watermarkText={props.watermarkText}
        slideNumber={props.slideNumber}
        cast={props.cast}
        docJson={props.docJson}
        defaultEmojiStyle={props.defaultEmojiStyle}
        canvasRef={props.canvasRef}
        scale={props.scale}
      />
    );
  }

  if (normalizedMode === "search" || SEARCH_SKIN_SET.has(normalizedSkin)) {
    return (
      <ClassicSearchSlideCanvas
        theme={props.theme}
        aspectRatio={props.aspectRatio}
        watermarkText={props.watermarkText}
        slideNumber={props.slideNumber}
        docJson={props.docJson}
        defaultEmojiStyle={props.defaultEmojiStyle}
        canvasRef={props.canvasRef}
        scale={props.scale}
      />
    );
  }

  const fase6Mode = defaultModeForFase6Skin(normalizedSkin);
  if (
    fase6Mode ||
    normalizedMode === "profile" ||
    normalizedMode === "story" ||
    normalizedMode === "story_notes" ||
    normalizedMode === "live" ||
    normalizedMode === "inbox" ||
    normalizedMode === "corpo"
  ) {
    return (
      <ClassicFase6SlideCanvas
        mode={fase6Mode || normalizedMode}
        skin={props.skin}
        theme={props.theme}
        aspectRatio={props.aspectRatio}
        watermarkText={props.watermarkText}
        slideNumber={props.slideNumber}
        cast={props.cast}
        docJson={props.docJson}
        defaultEmojiStyle={props.defaultEmojiStyle}
        canvasRef={props.canvasRef}
        scale={props.scale}
      />
    );
  }

  if (normalizedMode === "image" || IMAGE_SKIN_SET.has(normalizedSkin)) {
    return (
      <ClassicImageSlideCanvas
        skin={props.skin}
        aspectRatio={props.aspectRatio}
        watermarkText={props.watermarkText}
        slideNumber={props.slideNumber}
        docJson={props.docJson}
        canvasRef={props.canvasRef}
        scale={props.scale}
      />
    );
  }

  if (
    normalizedMode === "narration" ||
    normalizedMode === "lockscreen" ||
    normalizedMode === "call" ||
    normalizedSkin === "ios_lockscreen" ||
    CALL_SKIN_SET.has(normalizedSkin) ||
    NARRATION_SKIN_SET.has(normalizedSkin)
  ) {
    const editorialMode =
      normalizedSkin === "ios_lockscreen"
        ? "lockscreen"
        : CALL_SKIN_SET.has(normalizedSkin)
          ? "call"
          : normalizedMode === "lockscreen" || normalizedMode === "call"
            ? normalizedMode
            : "narration";
    return (
      <ClassicEditorialSlideCanvas
        mode={editorialMode}
        skin={props.skin}
        theme={props.theme}
        aspectRatio={props.aspectRatio}
        watermarkText={props.watermarkText}
        slideNumber={props.slideNumber}
        cast={props.cast}
        docJson={props.docJson}
        canvasRef={props.canvasRef}
        scale={props.scale}
      />
    );
  }

  if (normalizedMode === "post" || POST_SKIN_SET.has(normalizedSkin)) {
    return (
      <ClassicPostSlideCanvas
        skin={props.skin}
        theme={props.theme}
        aspectRatio={props.aspectRatio}
        watermarkText={props.watermarkText}
        slideNumber={props.slideNumber}
        cast={props.cast}
        docJson={props.docJson}
        defaultEmojiStyle={props.defaultEmojiStyle}
        canvasRef={props.canvasRef}
        scale={props.scale}
      />
    );
  }

  return (
    <ClassicChatSlideCanvas
      skin={props.skin}
      theme={props.theme}
      aspectRatio={props.aspectRatio}
      watermarkText={props.watermarkText}
      slideNumber={props.slideNumber}
      cast={props.cast}
      docJson={props.docJson}
      defaultWaWallpaperUrl={props.defaultWaWallpaperUrl}
      defaultEmojiStyle={props.defaultEmojiStyle}
      canvasRef={props.canvasRef}
      scale={props.scale}
      onMessageSelect={props.onMessageSelect}
      onContentFit={props.onContentFit}
    />
  );
};
