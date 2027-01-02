import type { IphoneStatus } from "@/bindings/IphoneStatus";

export const CODE_LENGTH = 6;

/** The digits of what was typed or pasted, e.g. "482 913". */
export function codeDigits(text: string): string {
  return text.replace(/\D/g, "").slice(0, CODE_LENGTH);
}

/** Whether an iPhone may ask or answer at any moment. */
export function needsPolling(status: IphoneStatus | undefined): boolean {
  return status !== undefined && status.on && status.paired === null;
}
