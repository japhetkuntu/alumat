"use client";

import { useEffect, useState } from "react";

const MESSAGES = [
  { from: "Ebo", color: "#c0392b", text: "Please who has paid the dues for this year?" },
  { from: "Auntie Grace", color: "#8e44ad", text: "I sent mine in March. Let me find the screenshot" },
  { from: "Kwesi 98", color: "#2471a3", text: "When is homecoming again?" },
  { from: "Maame", color: "#b9770e", text: "Scroll up, it was posted" },
  { from: "Kwesi 98", color: "#2471a3", text: "There are 847 messages up there 😭" },
  { from: "+233 24 ••• 0912", color: "#566573", text: "URGENT. New MoMo number for the dues. Send today" },
  { from: "Ebo", color: "#c0392b", text: "Ei. Who is this? Is it the treasurer?" },
  { from: "Auntie Grace", color: "#8e44ad", text: "I’ve already sent 500 to that number 😢" },
  { from: "Maame", color: "#b9770e", text: "Good morning everyone 🌹🌹🌹" },
];

/** A day in the group, one message at a time. Shows the whole story at once if motion is turned off. */
export function GroupChat() {
  const [count, setCount] = useState(3);
  useEffect(() => {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      setCount(MESSAGES.length);
      return;
    }
    const id = window.setInterval(() => {
      // Hold on the full conversation for a few beats before starting over.
      if (!document.hidden) setCount((n) => (n >= MESSAGES.length + 2 ? 1 : n + 1));
    }, 1900);
    return () => window.clearInterval(id);
  }, []);
  return (
    <figure className="wa-chat" aria-label="An illustration of a busy association group chat: dues lost in the scroll, and a member tricked into paying a scammer.">
      <div className="wa-chat-head" aria-hidden="true">
        <i>98</i>
        <div><strong>Class of ’98 Official</strong><span>1,019 members</span></div>
      </div>
      <div className="wa-chat-body" aria-hidden="true">
        {MESSAGES.slice(0, count).map((m) => (
          <p key={m.from + m.text} className="wa-msg"><b style={{ color: m.color }}>{m.from}</b>{m.text}</p>
        ))}
      </div>
      <figcaption className="wa-chat-note">An illustration. You have seen this group.</figcaption>
    </figure>
  );
}
