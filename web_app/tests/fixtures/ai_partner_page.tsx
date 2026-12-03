"use client";
import { useEffect } from "react";
import { AIStoryPartner } from "@/components/studio/ai/ai-story-partner";
import { useAuthStore } from "@/lib/auth-store";
import { useLanguageStore } from "@/lib/language-store";
export default function LocalAIReviewFixture() {
  useEffect(()=>{
    (window as unknown as {setFixtureLocale:(value:string)=>void}).setFixtureLocale=value=>useLanguageStore.getState().setLocale(value,{syncServer:false});
  },[]);
  const ready=useAuthStore(state=>state.isInitialized);
  return <main className="p-6"><h1>Local AI component fixture</h1>{ready&&<AIStoryPartner episodeId={103} seriesId={10} mode="modern" target={{id:"call",label:"Call"}} beforeAI={async()=>true} />}</main>;
}
