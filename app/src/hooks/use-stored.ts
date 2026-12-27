import { useState } from "react";

/** One of a few choices that is kept for the next time, under `key`. */
export function useStored<T extends string>(
  key: string,
  choices: readonly T[],
  first: T,
): [T, (choice: T) => void] {
  const [chosen, setChosen] = useState<T>(() => {
    const stored = localStorage.getItem(key);
    return choices.find((choice) => choice === stored) ?? first;
  });
  const choose = (choice: T) => {
    localStorage.setItem(key, choice);
    setChosen(choice);
  };
  return [chosen, choose];
}
