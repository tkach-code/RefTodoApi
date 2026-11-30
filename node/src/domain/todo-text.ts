/**
 * Removes leading and trailing Unicode White_Space.
 * Not String.prototype.trim(): that also strips U+FEFF (BOM), which is not White_Space.
 */
export function trimText(value: string): string {
  return value.replace(/^\p{White_Space}+|\p{White_Space}+$/gu, '');
}

/** Length in Unicode code points. `.length` counts UTF-16 code units, so an emoji would count as 2. */
export function textLength(value: string): number {
  let count = 0;
  for (const _ of value) {
    count++;
  }
  return count;
}
