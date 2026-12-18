// A spreadsheet runs a cell that starts like a formula, and members type their own names and job titles.
// A leading apostrophe makes it plain text. Numbers and phone numbers are left as they are.
const FORMULA = /^[=+\-@\t\r]/;
const PLAIN_NUMBER = /^[+-]?[\d\s().]+$/;

export function csvCell(value: unknown): string {
  let text = String(value ?? "");
  if (FORMULA.test(text) && !PLAIN_NUMBER.test(text)) text = `'${text}`;
  return `"${text.replace(/"/g, '""')}"`;
}
