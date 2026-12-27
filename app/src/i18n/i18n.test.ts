/// <reference types="node" />
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { afterEach, describe, expect, it } from "vitest";

import de from "./de.json";
import en from "./en.json";
import fr from "./fr.json";
import { setLanguage, t, withLabel } from ".";

const SRC = fileURLToPath(new URL("..", import.meta.url));

function sourceFiles(dir: string): string[] {
  return readdirSync(dir).flatMap((name: string) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name === "bindings" ? [] : sourceFiles(path);
    return /\.(ts|tsx)$/.test(name) && !name.endsWith(".test.ts") ? [path] : [];
  });
}

/** Every literal passed to `t(...)` or `tk(...)`, plus where it was found. */
function usedKeys(): Map<string, string> {
  const keys = new Map<string, string>();
  const call = /\bt(?:k)?\(\s*"((?:[^"\\]|\\.)*)"/g;
  for (const file of sourceFiles(SRC)) {
    for (const match of readFileSync(file, "utf8").matchAll(call)) {
      const key = JSON.parse(`"${match[1]}"`) as string;
      if (key) keys.set(key, file.slice(SRC.length));
    }
  }
  return keys;
}

/** Every `context` a text is asked for with, such as "altitude". */
function usedContexts(): string[] {
  const context = /\bcontext: "(\w+)"/g;
  return sourceFiles(SRC).flatMap((file) =>
    [...readFileSync(file, "utf8").matchAll(context)].map((match) => match[1]),
  );
}

const english = en as Record<string, string>;
const PLURAL = /_(one|many|other)$/;
/** The plural forms a language has, by the rules i18next goes by, too. */
const pluralForms = (language: string) =>
  new Intl.PluralRules(language).resolvedOptions().pluralCategories;

describe("translations", () => {
  const keys = usedKeys();
  const contexts = new RegExp(`_(${usedContexts().join("|")})$`);

  it("finds the texts in the source", () => {
    expect(keys.size).toBeGreaterThan(200);
  });

  it("has English plural forms for counted texts", () => {
    const missing = [...keys.keys()].filter(
      (key) => key.includes("{{count}}") && !(english[`${key}_one`] && english[`${key}_other`]),
    );
    expect(missing).toEqual([]);
  });

  describe.each([
    ["German", "de", de as Record<string, string>],
    ["French", "fr", fr as Record<string, string>],
  ])("in %s", (_, language, texts) => {
    it("has a text for every key", () => {
      const missing = [...keys]
        .flatMap(([key, file]) =>
          key.includes("{{count}}")
            ? pluralForms(language).map((form) => [`${key}_${form}`, file])
            : [[key, file]],
        )
        .filter(([key]) => !texts[key])
        .map(([key, file]) => `${key}  (${file})`);
      expect(missing).toEqual([]);
    });

    it("keeps placeholders", () => {
      const placeholders = (text: string): string[] =>
        [...(text.match(/\{\{\w+\}\}/g) ?? [])].sort();
      const broken = Object.entries(texts).filter(([key, text]) => {
        const expected = placeholders(key.replace(PLURAL, "")).filter(
          (p) => p !== "{{count}}" || !PLURAL.test(key),
        );
        return expected.some((p) => !placeholders(text).includes(p));
      });
      expect(broken.map(([key]) => key)).toEqual([]);
    });

    it("has no entries the code no longer uses", () => {
      const unused = Object.keys(texts).filter(
        (key) => !keys.has(key.replace(PLURAL, "").replace(contexts, "")),
      );
      expect(unused).toEqual([]);
    });
  });

  /** Lines of the source a pattern is found in. */
  const found = (pattern: RegExp, known: string[] = []) =>
    sourceFiles(SRC).flatMap((file) =>
      [...readFileSync(file, "utf8").matchAll(pattern)]
        .map(([text]) => text)
        .filter((text) => !known.some((part) => text.includes(part)))
        .map((text) => `${text}  (${file.slice(SRC.length)})`),
    );

  it("leaves no text of the pages untranslated", () => {
    // The sidebar has these two for a window narrower than the app allows.
    const known = ["RunningMate", ">Sidebar<", ">Displays the mobile sidebar.<"];
    expect(found(/>\s*[A-Z][a-z][^<>{}=;()]*<\//g, known)).toEqual([]);
    expect(found(/(?:aria-label|title|alt)="[A-Z][^"]*"/g)).toEqual([]);
    expect(found(/\} spm\b/g)).toEqual([]);
    expect(found(/[^(]CHANNELS\[channel\]\.unit/g)).toEqual([]);
  });

  it("puts a colon after a label by the rules of the language", () => {
    // Colours in a style sheet, not a text.
    expect(found(/\}: \$\{|\)\}: (?:\{|<\/)/g).filter((x) => !x.includes("ui/chart"))).toEqual([]);
  });

  it("calls the height in charts altitude", () => {
    expect(
      found(/(?:elevation: \{ label: |ChartCard title=\{|title: )t\("Elevation[^"]*"\)/g),
    ).toEqual([]);
  });

  it("writes French with protected spaces and the right apostrophe", () => {
    // A figure before the colon is a format such as H:MM:SS, not a sentence.
    const wrong = Object.values(fr).filter((text) => /[ ][:;?!%»]|« |'|[a-zé]:(?= |$)/.test(text));
    expect(wrong).toEqual([]);
  });
});

describe("the language", () => {
  afterEach(() => setLanguage("en"));

  it("is French throughout, not English", () => {
    setLanguage("fr");
    expect(t("Settings")).toBe("Réglages");
    expect(withLabel(t("Recovery time"), "12")).toBe("Temps de récupération\u00a0: 12");
    setLanguage("de");
    expect(withLabel(t("Recovery time"), "12")).toBe("Erholungszeit: 12");
  });

  it("counts by the French rules", () => {
    setLanguage("fr");
    const activities = (count: number) => t("{{count}} activities", { count });
    expect([0, 1, 2, 1_000_000, 1_000_001].map(activities)).toEqual([
      "0 activité",
      "1 activité",
      "2 activités",
      "1000000 d’activités",
      "1000001 activités",
    ]);
  });

  it("tells altitude from climb only where there are two words", () => {
    const both = () => [t("Elevation"), t("Elevation", { context: "altitude" })];
    expect(both()).toEqual(["Elevation", "Elevation"]);
    setLanguage("de");
    expect(both()).toEqual(["Höhenmeter", "Höhenmeter"]);
    setLanguage("fr");
    expect(both()).toEqual(["Dénivelé", "Altitude"]);
  });
});
