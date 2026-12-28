"use client";

import { CARD_GRID } from "@alumni/ui";
import { ReadMore } from "@alumni/ui";
import { useFilterCounts, withCount } from "@alumni/ui";
import { DetailSection, FactList, QuestionView, StageList, VariantTable } from "@/components/institution/config-details";
import { ChipRow, ZoomableImage } from "@alumni/ui";
import { richTextToPlain } from "@alumni/ui";
import { RichTextEditor } from "@alumni/ui";
import { useEffect, useMemo, useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { Plus, Package, Pencil, Trash2, ShoppingBag, X, ArrowUp, ArrowDown, ChevronDown } from "@alumni/ui";
import { Pagination } from "@alumni/ui";
import { Button } from "@alumni/ui";
import { TemplatePicker } from "@/components/institution/template-picker";
import { StoreTemplatesPanel } from "@/components/institution/store-templates-panel";
import { FormSheet, FormSection } from "@alumni/ui";
import { Input } from "@alumni/ui";
import { Label } from "@alumni/ui";
import { Textarea } from "@alumni/ui";
import { FormSelect } from "@alumni/ui";
import { Card, CardContent, CardHeader, CardTitle } from "@alumni/ui";
import { Badge } from "@alumni/ui";
import { ConfirmModal } from "@alumni/ui";
import { MultiImageUpload } from "@alumni/ui";
import { Table, TableHeader, TableBody, TableRow, TableHead, TableCell } from "@alumni/ui";
import { formatCurrency, formatCurrencyFit, formatDate } from "@alumni/ui";
import { cn } from "@alumni/ui";
import {
  getStoreProducts, createStoreProduct, updateStoreProduct, deleteStoreProduct, getStoreOrders,
  getStoreSettings, updateStoreSettings, updateStoreOrderDeliveryStatus, updateStoreOrderItem,
} from "@/lib/institution-api";
import {
  StoreConfigEditor, configFromProduct, configToBody, emptyConfigDraft, type ConfigDraft,
} from "@/components/institution/store-config-editor";
import { handleApiError } from "@/lib/api-client";
import { toast } from "sonner";
import { CardSkeleton } from "@alumni/ui";
import { EmptyState } from "@alumni/ui";
import type { StoreOrderItem, StoreProduct, StoreProductVariant } from "@/types";

const statusVariant: Record<string, "success" | "secondary" | "warning"> = {
  Active: "success",
  Draft: "warning",
  Archived: "secondary",
};

const orderStatusVariant: Record<string, "success" | "secondary" | "warning" | "destructive"> = {
  Successful: "success",
  Pending: "warning",
  Failed: "destructive",
};

const NOT_STARTED = "__not_started__";

interface RowValues {
  sku: string;
  priceAdjustment: string;
  quantityAvailable: string;
}

// Quantity starts empty rather than 0 so an admin has to say how many of each variant there are; 0 is a real answer (sold out).
const defaultRowValues: RowValues = { sku: "", priceAdjustment: "", quantityAvailable: "" };

interface FormState {
  name: string;
  description: string;
  price: string;
  quantityAvailable: string;
  deliveryInfo: string;
  status: string;
  images: File[];
  existingImageUrls: string[];
  optionTypes: string[];
  optionValuesRaw: Record<string, string>;
  /** Keyed by comboKey(optionTypes, combo) — sku/price-override/qty entered per variant combination. */
  variantRowValues: Record<string, RowValues>;
  /** What to show, what to ask and how to fulfil — see StoreConfigEditor. */
  config: ConfigDraft;
}

const emptyForm: FormState = {
  name: "", description: "", price: "", quantityAvailable: "", deliveryInfo: "", status: "Active",
  images: [], existingImageUrls: [],
  optionTypes: [], optionValuesRaw: {}, variantRowValues: {},
  config: emptyConfigDraft,
};

function parseValues(raw: string): string[] {
  const seen: string[] = [];
  raw.split(",").map((v) => v.trim()).filter(Boolean).forEach((v) => { if (!seen.includes(v)) seen.push(v); });
  return seen;
}

function cartesianCombos(optionTypes: string[], optionValues: Record<string, string[]>): Record<string, string>[] {
  if (optionTypes.length === 0) return [];
  return optionTypes.reduce<Record<string, string>[]>((acc, type) => {
    const values = optionValues[type] ?? [];
    if (values.length === 0) return [];
    return acc.flatMap((combo) => values.map((v) => ({ ...combo, [type]: v })));
  }, [{}]);
}

function comboKey(optionTypes: string[], options: Record<string, string>): string {
  return optionTypes.map((t) => options[t] ?? "").join("   ");
}

function buildOptionValuesRaw(optionTypes: string[], variants: StoreProductVariant[]): Record<string, string> {
  const raw: Record<string, string> = {};
  optionTypes.forEach((t) => {
    const seen: string[] = [];
    variants.forEach((v) => {
      const val = v.options[t];
      if (val && !seen.includes(val)) seen.push(val);
    });
    raw[t] = seen.join(", ");
  });
  return raw;
}

function ProductForm({ id, init, onSave, defaultDeliveryInfo, manageTemplatesHref }: {
  id: string; init: FormState; onSave: (f: FormState) => void; defaultDeliveryInfo?: string; manageTemplatesHref?: string;
}) {
  const [form, setForm] = useState(init);
  const [newOptionType, setNewOptionType] = useState("");
  const f = <K extends keyof FormState>(k: K, v: FormState[K]) => setForm((prev) => ({ ...prev, [k]: v }));

  const optionValues = useMemo(
    () => Object.fromEntries(form.optionTypes.map((t) => [t, parseValues(form.optionValuesRaw[t] ?? "")])),
    [form.optionTypes, form.optionValuesRaw]
  );
  const combos = useMemo(() => cartesianCombos(form.optionTypes, optionValues), [form.optionTypes, optionValues]);
  const hasVariants = combos.length > 0;
  // With variants, stock lives on each variant and the product's own total is just their sum.
  const variantQty = (key: string) => Number(form.variantRowValues[key]?.quantityAvailable) || 0;
  const variantStockTotal = combos.reduce((sum, options) => sum + variantQty(comboKey(form.optionTypes, options)), 0);
  const soldOutVariants = combos.filter((options) => variantQty(comboKey(form.optionTypes, options)) === 0).length;
  const [bulkQty, setBulkQty] = useState("");
  const applyBulkQty = () => {
    if (bulkQty.trim() === "" || Number(bulkQty) < 0) return;
    setForm((prev) => ({
      ...prev,
      variantRowValues: {
        ...prev.variantRowValues,
        ...Object.fromEntries(combos.map((options) => {
          const key = comboKey(prev.optionTypes, options);
          return [key, { ...(prev.variantRowValues[key] ?? defaultRowValues), quantityAvailable: String(Number(bulkQty)) }];
        })),
      },
    }));
  };

  const addOptionType = () => {
    const name = newOptionType.trim();
    if (!name || form.optionTypes.includes(name)) { setNewOptionType(""); return; }
    setForm((prev) => ({ ...prev, optionTypes: [...prev.optionTypes, name], optionValuesRaw: { ...prev.optionValuesRaw, [name]: "" } }));
    setNewOptionType("");
  };

  const removeOptionType = (name: string) => {
    setForm((prev) => {
      const nextRaw = { ...prev.optionValuesRaw };
      delete nextRaw[name];
      return { ...prev, optionTypes: prev.optionTypes.filter((t) => t !== name), optionValuesRaw: nextRaw };
    });
  };

  const updateRow = (key: string, patch: Partial<RowValues>) => setForm((prev) => ({
    ...prev,
    variantRowValues: { ...prev.variantRowValues, [key]: { ...(prev.variantRowValues[key] ?? defaultRowValues), ...patch } },
  }));

  return (
    <form id={id} className="space-y-5" onSubmit={(e) => { e.preventDefault(); onSave(form); }}>
          <FormSection title="The product">
          <div className="space-y-2"><Label>Product name</Label>
            <Input placeholder="e.g. Community hoodie" value={form.name} onChange={(e) => f("name", e.target.value)} required /></div>
          <div className="space-y-2"><Label>Description</Label>
            <RichTextEditor variant="compact" placeholder="What it is, sizes or materials, and anything buyers should know." minHeight={110} value={form.description} onChange={(v) => f("description", v)} /></div>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
            <div className="space-y-2"><Label>{form.optionTypes.length > 0 ? "Base price (GHS)" : "Price (GHS)"}</Label>
              <Input type="number" min="0" step="0.01" placeholder="150" value={form.price} onChange={(e) => f("price", e.target.value)} required />
              {form.optionTypes.length > 0 && (
                <p className="text-[12.5px] text-muted-foreground">Each option adds its extra amount to this price.</p>
              )}</div>
            {form.config.trackStock && !hasVariants && (
              <div className="space-y-2"><Label>Quantity available</Label>
                <Input type="number" min="0" placeholder="50" value={form.quantityAvailable} onChange={(e) => f("quantityAvailable", e.target.value)} required /></div>
            )}
            {form.config.trackStock && hasVariants && (
              <div className="space-y-2"><Label>Quantity available</Label>
                <p className="flex h-10 items-center border border-border bg-muted/40 px-3 text-[14px] font-semibold tabular-nums">{variantStockTotal.toLocaleString()}</p>
                <p className="text-[12.5px] text-muted-foreground">Added up from the variants below. Set the quantity for each variant there.</p></div>
            )}
          </div>
          <div className="space-y-2 sm:max-w-[calc(50%-0.5rem)]"><Label>Status</Label>
            <FormSelect className="w-full" value={form.status} onValueChange={(v) => f("status", v)}
              options={[
                { value: "Active", label: "Active, visible to members" },
                { value: "Draft", label: "Draft, hidden" },
                { value: "Archived", label: "Archived" },
              ]} /></div>
          <div className="space-y-2"><Label>Photos</Label>
            <MultiImageUpload files={form.images} existingUrls={form.existingImageUrls}
              onAddFile={(file) => setForm((prev) => ({ ...prev, images: [...prev.images, file] }))}
              onRemoveFile={(i) => setForm((prev) => ({ ...prev, images: prev.images.filter((_, idx) => idx !== i) }))}
              onRemoveExisting={(i) => setForm((prev) => ({ ...prev, existingImageUrls: prev.existingImageUrls.filter((_, idx) => idx !== i) }))}
              label="Add photo" /></div>
          </FormSection>

          <FormSection title="Delivery or pickup" hint="Shown to buyers on the product and in their order.">
          <div className="space-y-2">
            {defaultDeliveryInfo && <p className="text-[12px] text-muted-foreground -mt-0.5">Leave blank to use your store's default delivery info.</p>}
            <Textarea
              rows={2}
              value={form.deliveryInfo}
              onChange={(e) => f("deliveryInfo", e.target.value)}
              placeholder={defaultDeliveryInfo || "Pickup at the community office, Mon–Fri 9am–5pm."}
            />
          </div>
          </FormSection>

          <StoreConfigEditor
            value={form.config}
            onChange={(config) => setForm((prev) => ({ ...prev, config }))}
            deliveryInfo={form.deliveryInfo}
            onApplyTemplate={(t) => setForm((prev) => ({ ...prev, deliveryInfo: t.deliveryInfo ?? prev.deliveryInfo }))}
            manageTemplatesHref={manageTemplatesHref}
          />

          <div className="space-y-3 pt-2 border-t border-border/40">
            <div>
              <Label>Variants (optional)</Label>
              <p className="text-[12px] text-muted-foreground mt-0.5">
                Add option types like Size or Color to sell this product in multiple variants. Leave empty to sell it as a single simple product.{form.config.trackStock ? " When a product has variants, you set the quantity for each one." : ""}
              </p>
            </div>
            <TemplatePicker
              kind="Variants"
              noun="variant options template"
              hasContent={form.optionTypes.length > 0}
              summary={(t) => t.variantOptions.map((o) => `${o.name}: ${o.values.join(", ")}`).join(" · ")}
              manageHref={manageTemplatesHref}
              onUse={(t) => setForm((prev) => ({
                ...prev,
                optionTypes: t.variantOptions.map((o) => o.name),
                optionValuesRaw: Object.fromEntries(t.variantOptions.map((o) => [o.name, o.values.join(", ")])),
                // The combinations change with the options, so per-variant SKUs, price changes and quantities start fresh.
                variantRowValues: {},
              }))}
            />
            <div className="flex gap-2">
              <Input
                placeholder="Option type, e.g. Size"
                value={newOptionType}
                onChange={(e) => setNewOptionType(e.target.value)}
                onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); addOptionType(); } }}
              />
              <Button type="button" size="sm" variant="outline" onClick={addOptionType}>Add option</Button>
            </div>

            {form.optionTypes.length > 0 && (
              <div className="flex flex-wrap gap-2">
                {form.optionTypes.map((t) => (
                  <span key={t} className="inline-flex items-center gap-1.5 border border-border px-2.5 py-1 text-[12.5px] font-medium">
                    {t}
                    <button type="button" onClick={() => removeOptionType(t)} className="text-muted-foreground hover:text-destructive" aria-label={`Remove ${t}`}>
                      <X size={12} />
                    </button>
                  </span>
                ))}
              </div>
            )}

            {form.optionTypes.map((t) => (
              <div key={t} className="space-y-1">
                <Label className="text-[12.5px]">{t} values</Label>
                <Input
                  placeholder="Comma-separated, e.g. Small, Medium, Large"
                  value={form.optionValuesRaw[t] ?? ""}
                  onChange={(e) => setForm((prev) => ({ ...prev, optionValuesRaw: { ...prev.optionValuesRaw, [t]: e.target.value } }))}
                />
              </div>
            ))}

            {combos.length > 0 && (
              <div className="space-y-2 pt-1">
                <Label className="text-[12.5px]">Variants ({combos.length})</Label>
                {form.config.trackStock && (
                  <div className="space-y-2 border border-border bg-muted/30 p-3">
                    <p className="text-[13px] leading-relaxed">
                      Your options make <span className="font-semibold">{combos.length} variants</span>. Enter how many of each you have in stock. Buyers can only order a variant that has stock.
                    </p>
                    <div className="flex flex-wrap items-center gap-2">
                      <Input type="number" min="0" placeholder="Same for all" value={bulkQty} onChange={(e) => setBulkQty(e.target.value)}
                        onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); applyBulkQty(); } }} className="h-9 w-40" aria-label="Quantity to give every variant" />
                      <Button type="button" size="sm" variant="outline" onClick={applyBulkQty} disabled={bulkQty.trim() === "" || Number(bulkQty) < 0}>Set every variant</Button>
                    </div>
                  </div>
                )}
                <Table stackOnMobile>
                  <TableHeader>
                    <TableRow>
                      {form.optionTypes.map((t) => <TableHead key={t}>{t}</TableHead>)}
                      <TableHead>SKU</TableHead>
                      <TableHead>Extra price (added to base)</TableHead>
                      {form.config.trackStock && <TableHead>In stock</TableHead>}
                    </TableRow>
                  </TableHeader>
                  <TableBody>
                    {combos.map((options) => {
                      const key = comboKey(form.optionTypes, options);
                      const row = form.variantRowValues[key] ?? defaultRowValues;
                      return (
                        <TableRow key={key}>
                          {form.optionTypes.map((t) => <TableCell key={t} className="whitespace-nowrap">{options[t]}</TableCell>)}
                          <TableCell>
                            <Input value={row.sku} onChange={(e) => updateRow(key, { sku: e.target.value })} placeholder="Optional" className="h-9 min-w-[7rem]" />
                          </TableCell>
                          <TableCell>
                            <Input type="number" step="0.01" value={row.priceAdjustment} onChange={(e) => updateRow(key, { priceAdjustment: e.target.value })}
                              placeholder="0" className="h-9 min-w-[8rem]" />
                            <p className="mt-1 text-[12px] text-muted-foreground whitespace-nowrap">
                              Sells at {formatCurrency((Number(form.price) || 0) + (Number(row.priceAdjustment) || 0))}
                            </p>
                          </TableCell>
                          {form.config.trackStock && (
                            <TableCell>
                              <Input type="number" min="0" placeholder="Qty" value={row.quantityAvailable} onChange={(e) => updateRow(key, { quantityAvailable: e.target.value })}
                                required className="h-9 min-w-[6rem]" aria-label={`Quantity in stock for ${Object.values(options).join(" ")}`} />
                              {row.quantityAvailable !== "" && Number(row.quantityAvailable) === 0 && (
                                <p className="mt-1 text-[12px] font-medium text-destructive whitespace-nowrap">Sold out</p>
                              )}
                            </TableCell>
                          )}
                        </TableRow>
                      );
                    })}
                  </TableBody>
                </Table>
                {form.config.trackStock && (
                  <p className="text-[13px] text-muted-foreground">
                    <span className="font-semibold text-foreground tabular-nums">{variantStockTotal.toLocaleString()}</span> in stock across {combos.length} variants
                    {soldOutVariants > 0 && <> · <span className="font-medium text-destructive">{soldOutVariants} sold out</span></>}
                  </p>
                )}
              </div>
            )}
          </div>

          </form>
  );
}

function OrderItemRow({ orderId, item, index, paid }: { orderId: string; item: StoreOrderItem; index: number; paid: boolean }) {
  const qc = useQueryClient();
  const [stage, setStage] = useState(item.currentStage ?? "");
  const [note, setNote] = useState("");
  const [open, setOpen] = useState(false);
  const stages = item.stages ?? [];
  const answers = item.answers ?? [];
  const updateMut = useMutation({
    mutationFn: () => updateStoreOrderItem(orderId, index, { stage: stage && stage !== item.currentStage ? stage : undefined, note: note.trim() || undefined }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-store-orders"] }); setNote(""); toast.success("Item updated and the buyer has been notified"); },
    onError: (e) => toast.error(handleApiError(e)),
  });
  const canSubmit = (stage && stage !== item.currentStage) || note.trim().length > 0;

  return (
    <div className="py-2.5 space-y-2 text-[12.5px]">
      <div className="flex items-center justify-between gap-2">
        <span className="text-foreground">
          {item.productName}
          {item.variantOptions && Object.keys(item.variantOptions).length > 0 && (
            <span className="text-muted-foreground"> ({Object.values(item.variantOptions).join(" / ")})</span>
          )}
          {" "}× {item.quantity}
        </span>
        <span className="flex items-center gap-2">
          {item.currentStage && <Badge variant="info" size="sm">{item.currentStage}</Badge>}
          <span className="text-muted-foreground">{formatCurrency(item.unitPrice * item.quantity)}</span>
        </span>
      </div>

      {answers.length > 0 && (
        <dl className="grid grid-cols-1 sm:grid-cols-2 gap-x-6 gap-y-1 bg-muted/30 px-3 py-2">
          {answers.map((a) => (
            <div key={`${a.section}:${a.key}`} className="min-w-0">
              <dt className="text-[12px] text-muted-foreground">{a.section === "Delivery" ? "Delivery: " : ""}{a.label}</dt>
              <dd className="break-words">
                {a.type === "File" ? <a href={a.value} target="_blank" rel="noreferrer" className="text-accent underline">Open file</a> : a.value}
              </dd>
            </div>
          ))}
        </dl>
      )}

      {stages.length > 0 && paid && (
        <div className="space-y-2">
          <button type="button" className="text-[12px] font-semibold text-accent hover:underline" onClick={() => setOpen((v) => !v)}>
            {open ? "Hide progress" : "Update progress"}
          </button>
          {open && (
            <div className="space-y-2 border border-border/60 p-3">
              <div className="flex items-center gap-2 flex-wrap">
                <FormSelect className="h-9 text-[12.5px] min-w-[10rem]" value={stage} onValueChange={setStage} options={stages.map((s) => ({ value: s, label: s }))} placeholder="Choose a stage" />
                <Input className="h-9 flex-1 min-w-[10rem]" placeholder="Note for the buyer (optional)" value={note} onChange={(e) => setNote(e.target.value)} />
                <Button type="button" size="sm" disabled={!canSubmit} isLoading={updateMut.isPending} onClick={() => updateMut.mutate()}>Update</Button>
              </div>
              {(item.updates ?? []).length > 0 && (
                <ul className="space-y-1 text-[12px] text-muted-foreground">
                  {[...(item.updates ?? [])].reverse().map((u, i) => (
                    <li key={i}>{formatDate(u.changedAt)}{u.stage ? ` · ${u.stage}` : ""}{u.note ? ` · ${u.note}` : ""}{u.changedByStaffName ? ` (${u.changedByStaffName})` : ""}</li>
                  ))}
                </ul>
              )}
            </div>
          )}
        </div>
      )}
    </div>
  );
}

export default function AdminStorePage() {
  const [tab, setTab] = useState<"Products" | "Orders" | "Templates">("Products");
  // The product form links here to manage templates (in a new browser tab, so a half-filled product is kept).
  useEffect(() => {
    if (new URLSearchParams(window.location.search).get("tab") === "templates") setTab("Templates");
  }, []);
  const [showCreate, setShowCreate] = useState(false);
  const [editProduct, setEditProduct] = useState<StoreProduct | null>(null);
  // The products opened to read their options, questions and stages in place, without going into edit.
  const [openProducts, setOpenProducts] = useState<Set<string>>(new Set());
  const toggleProduct = (pid: string) => setOpenProducts((cur) => { const next = new Set(cur); if (next.has(pid)) next.delete(pid); else next.add(pid); return next; });
  const [deleteTarget, setDeleteTarget] = useState<StoreProduct | null>(null);
  const [statusFilter, setStatusFilter] = useState("");

  const statusCounts = useFilterCounts(["admin-store-products"], ["", "Active", "Draft", "Archived"], async (s) => (await getStoreProducts(1, 1, s || undefined)).totalCount);
  const [page, setPage] = useState(1);
  const [orderPage, setOrderPage] = useState(1);
  const pageSize = 20;
  const qc = useQueryClient();

  const { data, isLoading } = useQuery({
    queryKey: ["admin-store-products", statusFilter, page],
    queryFn: () => getStoreProducts(page, pageSize, statusFilter || undefined),
    placeholderData: (prev) => prev,
    enabled: tab === "Products",
  });

  const { data: orderData, isLoading: ordersLoading } = useQuery({
    queryKey: ["admin-store-orders", orderPage],
    queryFn: () => getStoreOrders(orderPage, pageSize),
    placeholderData: (prev) => prev,
    enabled: tab === "Orders",
  });

  const { data: settings } = useQuery({ queryKey: ["admin-store-settings"], queryFn: getStoreSettings });
  const deliveryStages = settings?.deliveryStages ?? [];
  const [editingSettings, setEditingSettings] = useState(false);
  const [defaultDeliveryDraft, setDefaultDeliveryDraft] = useState("");
  const [deliveryStagesDraft, setDeliveryStagesDraft] = useState<string[]>([]);
  const settingsMut = useMutation({
    mutationFn: () => updateStoreSettings({
      defaultDeliveryInfo: defaultDeliveryDraft || undefined,
      deliveryStages: deliveryStagesDraft.map((s) => s.trim()).filter(Boolean),
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-store-settings"] }); setEditingSettings(false); toast.success("Store settings updated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const moveStage = (i: number, dir: -1 | 1) => setDeliveryStagesDraft((prev) => {
    const j = i + dir;
    if (j < 0 || j >= prev.length) return prev;
    const next = [...prev];
    [next[i], next[j]] = [next[j], next[i]];
    return next;
  });

  const deliveryStatusMut = useMutation({
    mutationFn: ({ orderId, status }: { orderId: string; status: string | null }) => updateStoreOrderDeliveryStatus(orderId, status),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-store-orders"] }); toast.success("Delivery status updated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  /** A product with variants holds its stock on the variants, so its own figure is their sum. */
  const stockFor = (f: FormState) => {
    if (!f.config.trackStock) return 0;
    const optionValues = Object.fromEntries(f.optionTypes.map((t) => [t, parseValues(f.optionValuesRaw[t] ?? "")]));
    const combos = cartesianCombos(f.optionTypes, optionValues);
    if (f.optionTypes.length === 0 || combos.length === 0) return Number(f.quantityAvailable);
    return combos.reduce((sum, options) => sum + (Number(f.variantRowValues[comboKey(f.optionTypes, options)]?.quantityAvailable) || 0), 0);
  };

  const buildVariantFields = (f: FormState) => {
    const optionValues = Object.fromEntries(f.optionTypes.map((t) => [t, parseValues(f.optionValuesRaw[t] ?? "")]));
    const combos = cartesianCombos(f.optionTypes, optionValues);
    const hasVariants = f.optionTypes.length > 0 && combos.length > 0;
    return {
      variantOptionTypes: hasVariants ? f.optionTypes : undefined,
      variants: hasVariants
        ? combos.map((options) => {
            const key = comboKey(f.optionTypes, options);
            const row = f.variantRowValues[key] ?? defaultRowValues;
            return {
              options,
              sku: row.sku.trim() || undefined,
              priceAdjustment: row.priceAdjustment.trim() !== "" ? Number(row.priceAdjustment) : 0,
              quantityAvailable: Number(row.quantityAvailable) || 0,
            };
          })
        : undefined,
    };
  };

  const createMut = useMutation({
    mutationFn: (f: FormState) => createStoreProduct({
      name: f.name, description: f.description || undefined, price: Number(f.price),
      quantityAvailable: stockFor(f), deliveryInfo: f.deliveryInfo || undefined,
      status: f.status, images: f.images.length > 0 ? f.images : undefined,
      config: configToBody(f.config),
      ...buildVariantFields(f),
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-store-products"] }); setShowCreate(false); toast.success("Product created"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const updateMut = useMutation({
    mutationFn: ({ id, f }: { id: string; f: FormState }) => updateStoreProduct(id, {
      name: f.name, description: f.description || undefined, price: Number(f.price),
      quantityAvailable: stockFor(f), deliveryInfo: f.deliveryInfo || undefined,
      status: f.status, images: f.images.length > 0 ? f.images : undefined,
      existingImageUrls: f.existingImageUrls.length > 0 ? f.existingImageUrls : undefined,
      config: configToBody(f.config),
      ...buildVariantFields(f),
    }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-store-products"] }); setEditProduct(null); toast.success("Product updated"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const deleteMut = useMutation({
    mutationFn: (id: string) => deleteStoreProduct(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin-store-products"] }); setDeleteTarget(null); toast.success("Product deleted"); },
    onError: (e) => toast.error(handleApiError(e)),
  });

  const products = data?.results ?? [];
  const totalPages = data?.totalPages ?? 1;
  const orders = orderData?.results ?? [];
  const orderTotalPages = orderData?.totalPages ?? 1;

  return (
    <div className="p-4 sm:p-[26px] max-w-[1240px] mx-auto space-y-5">
      <header className="flex items-end justify-between gap-4 flex-wrap">
        <div>
          <h1 className="text-[20px] sm:text-[25px] font-bold m-0">Store</h1>
          <p className="text-muted-foreground text-[13px] mt-1.5">List products for members to buy. Delivery is handled by your team outside the platform.</p>
        </div>
        {tab === "Products" && (
          <Button onClick={() => setShowCreate(true)}>
            <Plus size={15} />Add product
          </Button>
        )}
      </header>

      <div className="flex gap-6 border-b border-border">
        {(["Products", "Orders", "Templates"] as const).map((t) => (
          <button
            key={t}
            onClick={() => setTab(t)}
            className={cn(
              "pb-3 text-[13.5px] font-medium whitespace-nowrap border-b-2 -mb-px transition-colors",
              tab === t ? "text-accent border-accent font-semibold" : "text-muted-foreground border-transparent hover:text-foreground"
            )}
          >
            {t}
          </button>
        ))}
      </div>

      {tab === "Products" && (
        <>
          <Card className="border-border/60">
            <CardContent className="p-4 space-y-4">
              <div className="flex items-center justify-between gap-3 flex-wrap">
                <div>
                  <p className="text-[13px] font-semibold">Store settings</p>
                  <p className="text-[12px] text-muted-foreground mt-0.5">Default delivery info and delivery stages applied across your store.</p>
                </div>
                {!editingSettings && (
                  <Button size="sm" variant="outline" onClick={() => {
                    setDefaultDeliveryDraft(settings?.defaultDeliveryInfo ?? "");
                    setDeliveryStagesDraft(settings?.deliveryStages ?? []);
                    setEditingSettings(true);
                  }}>
                    Edit
                  </Button>
                )}
              </div>

              <div className="space-y-2">
                <p className="text-[12.5px] font-medium">Default delivery info</p>
                {editingSettings ? (
                  <Textarea rows={2} value={defaultDeliveryDraft} onChange={(e) => setDefaultDeliveryDraft(e.target.value)} placeholder="Pickup at the community office, Mon–Fri 9am–5pm." />
                ) : (
                  <p className="text-[12.5px] text-foreground">{settings?.defaultDeliveryInfo || "Not set. New products need their own delivery info."}</p>
                )}
              </div>

              <div className="space-y-2 pt-2 border-t border-border/40">
                <div>
                  <p className="text-[12.5px] font-medium">Delivery stages</p>
                  <p className="text-[12px] text-muted-foreground mt-0.5">
                    Optional: define stages (e.g. Packed, Shipped, Delivered) to track each order&apos;s fulfillment progress. Leave empty to skip delivery tracking.
                  </p>
                </div>
                {editingSettings ? (
                  <div className="space-y-2">
                    {deliveryStagesDraft.map((stage, i) => (
                      <div key={i} className="flex items-center gap-2">
                        <Input
                          value={stage}
                          onChange={(e) => setDeliveryStagesDraft((prev) => prev.map((s, idx) => (idx === i ? e.target.value : s)))}
                          placeholder={`Stage ${i + 1}`}
                        />
                        <Button type="button" size="sm" variant="ghost" disabled={i === 0} onClick={() => moveStage(i, -1)} title="Move up" aria-label="Move up">
                          <ArrowUp size={13} />
                        </Button>
                        <Button type="button" size="sm" variant="ghost" disabled={i === deliveryStagesDraft.length - 1} onClick={() => moveStage(i, 1)} title="Move down" aria-label="Move down">
                          <ArrowDown size={13} />
                        </Button>
                        <Button type="button" size="sm" variant="ghost" className="text-destructive hover:bg-destructive/10" onClick={() => setDeliveryStagesDraft((prev) => prev.filter((_, idx) => idx !== i))} title="Remove" aria-label="Remove stage">
                          <X size={14} />
                        </Button>
                      </div>
                    ))}
                    <Button type="button" size="sm" variant="outline" onClick={() => setDeliveryStagesDraft((prev) => [...prev, ""])}>
                      <Plus size={13} />Add stage
                    </Button>
                  </div>
                ) : deliveryStages.length > 0 ? (
                  <div className="flex flex-wrap gap-1.5">
                    {deliveryStages.map((s) => <Badge key={s} variant="neutral" size="sm">{s}</Badge>)}
                  </div>
                ) : (
                  <p className="text-[12.5px] text-muted-foreground">Not set. Delivery status tracking is off.</p>
                )}
              </div>

              {editingSettings && (
                <div className="flex gap-2">
                  <Button size="sm" isLoading={settingsMut.isPending} loadingText="Saving" onClick={() => settingsMut.mutate()}>Save store settings</Button>
                  <Button size="sm" variant="outline" onClick={() => setEditingSettings(false)}>Cancel</Button>
                </div>
              )}
            </CardContent>
          </Card>

          <FormSheet
            open={showCreate || editProduct !== null}
            onClose={() => { setShowCreate(false); setEditProduct(null); }}
            title={editProduct ? "Edit product" : "Add a product"}
            description={editProduct ? editProduct.name : "Members buy it online and you follow each order through to delivery."}
            formId="product-form"
            submitLabel={editProduct ? "Save changes" : "Add product"}
            saving={createMut.isPending || updateMut.isPending}
            size="lg"
          >
            {editProduct ? (
              <ProductForm
                key={editProduct.id}
                id="product-form"
                init={{
                name: editProduct.name, description: editProduct.description ?? "",
                price: String(editProduct.price), quantityAvailable: String(editProduct.quantityAvailable),
                deliveryInfo: editProduct.deliveryInfo ?? "", status: editProduct.status,
                images: [], existingImageUrls: editProduct.imageUrls ?? [],
                config: configFromProduct(editProduct),
                optionTypes: editProduct.variantOptionTypes ?? [],
                optionValuesRaw: buildOptionValuesRaw(editProduct.variantOptionTypes ?? [], editProduct.variants ?? []),
                variantRowValues: Object.fromEntries(
                  (editProduct.variants ?? []).map((v) => [
                    comboKey(editProduct.variantOptionTypes ?? [], v.options),
                    {
                      sku: v.sku ?? "",
                      priceAdjustment: v.priceAdjustment ? String(v.priceAdjustment) : "",
                      quantityAvailable: String(v.quantityAvailable),
                    },
                  ])
                ),
                }}
                onSave={(f) => updateMut.mutate({ id: editProduct.id, f })}
                defaultDeliveryInfo={settings?.defaultDeliveryInfo ?? undefined}
                manageTemplatesHref="/store?tab=templates"
              />
            ) : showCreate ? (
              <ProductForm id="product-form" init={emptyForm} onSave={(f) => createMut.mutate(f)}
                defaultDeliveryInfo={settings?.defaultDeliveryInfo ?? undefined} manageTemplatesHref="/store?tab=templates" />
            ) : null}
          </FormSheet>

          <ChipRow label="Filter" activeKey={String(statusFilter)}>
            {["", "Active", "Draft", "Archived"].map((s) => (
              <button
                key={s}
                aria-pressed={statusFilter === s}
                onClick={() => { setStatusFilter(s); setPage(1); }}
                className={cn(
                  "px-3 py-1.5 border text-[12.5px] font-semibold transition-colors",
                  statusFilter === s ? "bg-primary/10 text-primary border-primary/30" : "bg-white text-foreground border-border hover:bg-muted"
                )}
              >
                {withCount(s === "" ? "All" : s, statusCounts[s])}
              </button>
            ))}
          </ChipRow>

          {isLoading ? (
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-5">
              {Array.from({ length: 6 }).map((_, i) => <CardSkeleton key={i} />)}
            </div>
          ) : products.length === 0 ? (
            <EmptyState icon={<Package size={40} />} title="The store sells to your members" description="Add merchandise or other items with prices and options. Members buy online and you follow each order through to delivery." action={<Button onClick={() => setShowCreate(true)}><Plus size={14} />Add product</Button>} />
          ) : (
            <div className={`grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-5 ${CARD_GRID}`}>
              {products.map((p) => (
                <Card key={p.id} className="flex flex-col overflow-hidden">
                  {p.imageUrls && p.imageUrls.length > 0 ? (
                    <ZoomableImage src={p.imageUrls[0]} alt={p.name} wrapperClassName="h-40 w-full" className="w-full h-full object-cover" />
                  ) : (
                    <div className="w-full h-40 bg-muted/40 flex items-center justify-center">
                      <Package size={28} className="text-muted-foreground" />
                    </div>
                  )}
                  <CardContent className="flex-1 flex flex-col p-4 space-y-2">
                    <div className="flex items-start justify-between gap-2">
                      <h3 className="font-bold text-[14px] leading-snug line-clamp-2">{p.name}</h3>
                      <Badge variant={statusVariant[p.status] ?? "secondary"} size="sm">{p.status}</Badge>
                    </div>
                    <p className="text-[15px] font-bold text-primary">
                      {p.variants && p.variants.length > 0 && Math.min(...p.variants.map((v) => v.price)) !== Math.max(...p.variants.map((v) => v.price)) ? "From " : ""}{formatCurrency(p.variants && p.variants.length > 0 ? Math.min(...p.variants.map((v) => v.price)) : p.price)}{p.priceLabel && <span className="text-[12px] font-normal text-muted-foreground"> {p.priceLabel}</span>}
                    </p>
                    <p className="text-[12px] text-muted-foreground">
                      {p.trackStock === false ? "Unlimited availability" : `${p.quantityAvailable} in stock`}
                      {p.variants && p.variants.length > 0 && ` · ${p.variants.length} variant${p.variants.length === 1 ? "" : "s"}`}
                      {(p.fields?.length ?? 0) > 0 && ` · ${p.fields!.length} question${p.fields!.length === 1 ? "" : "s"}`}
                      {(p.stages?.length ?? 0) > 0 && ` · ${p.stages!.length} stages`}
                    </p>
                    {p.description && <ReadMore lines={2} className="text-[12px] text-muted-foreground">{richTextToPlain(p.description)}</ReadMore>}
                    {openProducts.has(p.id) && (
                      <div id={`product-${p.id}`} className="space-y-4 border-t border-border/40 pt-3">
                        {p.variants && p.variants.length > 0 && (
                          <DetailSection title="Options and prices">
                            <VariantTable optionTypes={p.variantOptionTypes ?? []} variants={p.variants} trackStock={p.trackStock !== false} />
                          </DetailSection>
                        )}
                        {(p.details?.length ?? 0) > 0 && (
                          <DetailSection title="Details shown to buyers"><FactList items={p.details!} /></DetailSection>
                        )}
                        {(p.fields?.length ?? 0) > 0 && (
                          <DetailSection title="What buyers are asked"><QuestionView fields={p.fields!} /></DetailSection>
                        )}
                        {(p.deliveryFields?.length ?? 0) > 0 && (
                          <DetailSection title="Delivery or pickup details collected"><QuestionView fields={p.deliveryFields!} /></DetailSection>
                        )}
                        {p.deliveryInfo && (
                          <DetailSection title="Delivery or pickup instructions"><ReadMore lines={3} className="text-[13px] text-muted-foreground">{richTextToPlain(p.deliveryInfo)}</ReadMore></DetailSection>
                        )}
                        {(p.stages?.length ?? 0) > 0 && (
                          <DetailSection title="How an order moves" hint="This product's own stages."><StageList stages={p.stages!} /></DetailSection>
                        )}
                        {!(p.variants?.length || p.details?.length || p.fields?.length || p.deliveryFields?.length || p.deliveryInfo || p.stages?.length) && (
                          <p className="text-[12.5px] text-muted-foreground">A simple product: no options, questions or extra details.</p>
                        )}
                      </div>
                    )}
                    <div className="flex items-center gap-2 pt-2 mt-auto border-t border-border/40">
                      <Button
                        size="sm" variant="ghost" className="h-9 gap-1 px-2 text-[12px] font-bold"
                        data-card-more aria-expanded={openProducts.has(p.id)} aria-controls={`product-${p.id}`} onClick={() => toggleProduct(p.id)}
                      >
                        {openProducts.has(p.id) ? "Hide" : "Details"}
                        <ChevronDown size={13} className={cn("transition-transform", openProducts.has(p.id) && "rotate-180")} />
                      </Button>
                      <Button size="sm" variant="outline" className="flex-1 h-9 text-[12px] font-bold gap-1" onClick={() => setEditProduct(p)}>
                        <Pencil size={12} />Edit
                      </Button>
                      <Button size="sm" variant="ghost" className="h-9 px-2 text-destructive hover:bg-destructive/10" onClick={() => setDeleteTarget(p)} title="Delete">
                        <Trash2 size={13} />
                      </Button>
                    </div>
                  </CardContent>
                </Card>
              ))}
            </div>
          )}
          <Pagination page={page} totalPages={totalPages} onPageChange={setPage} />
        </>
      )}

      {tab === "Templates" && <StoreTemplatesPanel />}

      {tab === "Orders" && (
        <>
          {ordersLoading ? (
            <div className="space-y-3">
              {Array.from({ length: 5 }).map((_, i) => <CardSkeleton key={i} />)}
            </div>
          ) : orders.length === 0 ? (
            <EmptyState icon={<ShoppingBag size={40} />} title="Paid orders appear here" description="Once members start buying, each paid order shows up here so you can follow it through to delivery." />
          ) : (
            <div className="space-y-3">
              {orders.map((o) => (
                <Card key={o.id}>
                  <CardContent className="p-4 space-y-2">
                    <div className="flex items-start justify-between gap-2 flex-wrap">
                      <div>
                        <p className="text-[13px] font-bold">Order #{o.orderNumber}</p>
                        <p className="text-[12px] text-muted-foreground">{o.memberName ?? o.memberEmail ?? "Member"} · {formatDate(o.createdAt)}</p>
                      </div>
                      <div className="flex items-center gap-2">
                        <Badge variant={orderStatusVariant[o.status] ?? "secondary"} size="sm">{o.status}</Badge>
                        <span className="text-[14px] font-bold">{formatCurrencyFit(o.totalAmount)}</span>
                      </div>
                    </div>

                    {deliveryStages.length > 0 && o.items.some((it) => (it.stages ?? []).length === 0) && (
                      <div className="flex items-center gap-2 flex-wrap pt-1">
                        <span className="text-[12px] font-semibold text-muted-foreground">Delivery status:</span>
                        <FormSelect
                          className="h-9 text-[12.5px] min-w-[9rem]"
                          value={o.deliveryStatus ?? NOT_STARTED}
                          onValueChange={(v) => deliveryStatusMut.mutate({ orderId: o.id, status: v === NOT_STARTED ? null : v })}
                          options={[{ value: NOT_STARTED, label: "Not started" }, ...deliveryStages.map((s) => ({ value: s, label: s }))]}
                        />
                        {o.deliveryStatus && <Badge variant="info" size="sm">{o.deliveryStatus}</Badge>}
                      </div>
                    )}

                    <div className="divide-y divide-border/40 border-t border-border/40 pt-1">
                      {o.items.map((item, i) => (
                        <OrderItemRow key={i} orderId={o.id} item={item} index={i} paid={o.status === "Successful"} />
                      ))}
                    </div>
                  </CardContent>
                </Card>
              ))}
            </div>
          )}
          <Pagination page={orderPage} totalPages={orderTotalPages} onPageChange={setOrderPage} />
        </>
      )}

      <ConfirmModal
        open={!!deleteTarget}
        title="Delete Product"
        message={`Delete "${deleteTarget?.name}"? This cannot be undone.`}
        confirmLabel="Delete"
        variant="destructive"
        isLoading={deleteMut.isPending}
        onConfirm={() => deleteTarget && deleteMut.mutate(deleteTarget.id)}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
}
