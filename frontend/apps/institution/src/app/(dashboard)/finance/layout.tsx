import { FinanceShell } from "@/components/institution/finance/finance-shell";

export default function FinanceLayout({ children }: { children: React.ReactNode }) {
  return <FinanceShell>{children}</FinanceShell>;
}
