/**
 * What a fundraiser's date means to the member. Dues are owed by it; a fundraiser only ends on it, and one
 * that is still open afterwards still takes gifts, so it must not read as overdue.
 */
export function fundraiserDateLabel(deadline: string, isMembership: boolean): "Due" | "Was due" | "Ends" {
  const passed = new Date(deadline).getTime() < Date.now();
  return passed ? "Was due" : isMembership ? "Due" : "Ends";
}
