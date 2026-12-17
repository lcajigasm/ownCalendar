// SPDX-License-Identifier: MPL-2.0
import { LaunchProps, open, showHUD } from "@raycast/api";

type Args = { action: "search" | "new" | "day"; value: string };

export default async function command({ arguments: args }: LaunchProps<{ arguments: Args }>) {
  const keys = { search: "q", new: "text", day: "date" };
  const value = args.value.trim();
  if (!value || value.length > 2048 || /[\u0000-\u001f]/.test(value)) {
    return showHUD("Revisa el texto");
  }
  if (args.action === "day" && !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return showHUD("Usa AAAA-MM-DD");
  }
  return open(`owncalendar://${args.action}?${keys[args.action]}=${encodeURIComponent(value)}`);
}
