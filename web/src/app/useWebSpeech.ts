"use client";
import { useCallback, useEffect, useRef, useState } from "react";

type SpeechRecognitionEventLike = Event & {
  resultIndex: number;
  results: ArrayLike<ArrayLike<{ transcript: string; confidence: number }> & { isFinal: boolean }>;
};
type SpeechRecognitionLike = {
  continuous: boolean;
  interimResults: boolean;
  lang: string;
  onstart: (() => void) | null;
  onend: (() => void) | null;
  onerror: ((event: Event & { error?: string }) => void) | null;
  onresult: ((event: SpeechRecognitionEventLike) => void) | null;
  start: () => void;
  stop: () => void;
  abort: () => void;
};
type SpeechRecognitionConstructor = new () => SpeechRecognitionLike;

declare global {
  interface Window {
    SpeechRecognition?: SpeechRecognitionConstructor;
    webkitSpeechRecognition?: SpeechRecognitionConstructor;
  }
}

export function useWebSpeech(onFinal: (text: string) => void) {
  const recognitionRef = useRef<SpeechRecognitionLike | null>(null);
  const [supported, setSupported] = useState(false);
  const [listening, setListening] = useState(false);
  const [interim, setInterim] = useState("");
  const [error, setError] = useState("");

  useEffect(() => {
    const Constructor = window.SpeechRecognition ?? window.webkitSpeechRecognition;
    setSupported(Boolean(Constructor));
    if (!Constructor) return;
    const recognition = new Constructor();
    recognition.continuous = true;
    recognition.interimResults = true;
    recognition.lang = "pt-BR";
    recognition.onstart = () => { setListening(true); setError(""); };
    recognition.onend = () => { setListening(false); setInterim(""); };
    recognition.onerror = event => {
      setListening(false);
      if (event.error !== "aborted") setError(event.error || "falha no reconhecimento");
    };
    recognition.onresult = event => {
      let partial = "";
      for (let i = event.resultIndex; i < event.results.length; i += 1) {
        const result = event.results[i];
        const text = result[0]?.transcript?.trim() ?? "";
        if (result.isFinal && text) onFinal(text);
        else partial += text;
      }
      setInterim(partial);
    };
    recognitionRef.current = recognition;
    return () => { recognition.onresult = null; recognition.abort(); recognitionRef.current = null; };
  }, [onFinal]);

  const start = useCallback(() => {
    setError("");
    try { recognitionRef.current?.start(); } catch { /* already running */ }
  }, []);
  const stop = useCallback(() => recognitionRef.current?.stop(), []);
  return { supported, listening, interim, error, start, stop };
}
