import { useEffect, useState } from "react";

const now = () => Math.floor(Date.now() / 1000);

/** The time in Unix seconds, looked at again every `interval` ms. */
export function useNow(interval: number): number {
  const [time, setTime] = useState(now);
  useEffect(() => {
    const timer = setInterval(() => setTime(now()), interval);
    return () => clearInterval(timer);
  }, [interval]);
  return time;
}
