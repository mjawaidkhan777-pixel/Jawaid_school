export interface SchoolClass { id: string; name: string; level: number }

export interface FeeType { id: string; code: string; name: string; sibling_discount_applies: boolean }

export interface FeeStructure { id: string; class_id: string; fee_type_id: string; amount_minor: number; frequency: string }

export interface FamilyRow {
  id: string;
  family_code: string;
  guardian_name: string;
  guardian_national_id: string;
  guardian_phone: string | null;
  sibling_discount_override: number | null;
  active_children: number;
}

export interface Student {
  id: string;
  admission_no: string;
  first_name: string;
  last_name: string;
  date_of_birth: string;
  status: 'active' | 'left' | 'graduated';
  allergies: string[];
  photo_url: string | null;
  class_id: string | null;
  class_name: string | null;
  family_id: string;
  family_code?: string;
  active_card_id?: string | null;
  wallet_balance_minor?: number | null;
}

export interface FamilyDetail extends Omit<FamilyRow, 'active_children'> {
  sibling_discount_override_reason: string | null;
  students: Student[];
}

export interface SiblingPolicy {
  id?: string;
  effectiveFrom?: string;
  enabled: boolean;
  valueType: 'percent' | 'fixed';
  defaultValue: number;
  positionValues: number[];
  fullFeeRule: 'eldest_by_age' | 'highest_fee';
  stackingRule: 'cap' | 'greater';
  maxCombinedPercent: number;
  roundingUnitMinor: number;
}

export interface BillLine { kind: 'charge' | 'sibling_discount' | 'scholarship'; feeTypeId: string; description: string; amountMinor: number }

export interface StudentBill {
  studentId: string;
  name: string;
  siblingPosition: number;
  discountValue: number;
  lines: BillLine[];
  grossMinor: number;
  siblingDiscountMinor: number;
  scholarshipMinor: number;
  totalMinor: number;
}

export interface FamilyBill { students: StudentBill[]; grossMinor: number; totalMinor: number; savedMinor: number; policy: SiblingPolicy }

export interface InvoiceRow {
  id: string;
  voucher_no: string;
  period: string;
  status: 'unpaid' | 'partial' | 'paid' | 'void';
  due_date: string;
  total_minor: number;
  paid_minor: number;
  sibling_position: number;
  student_name: string;
  family_code: string;
}

export interface InvoiceDetail extends InvoiceRow {
  student_id: string;
  admission_no: string;
  currency: string;
  lines: { kind: BillLine['kind']; description: string; amount_minor: number }[];
  qrPayload: string;
}

export interface PosItem { id: string; name: string; category: string; price_minor: number; allergens: string[] }

export interface DashboardSummary {
  school: { name: string; currency: string; timezone: string };
  active_students: number;
  families: number;
  outstanding_minor: number;
  overdue_invoices: number;
  collected_this_month_minor: number;
  sibling_discount_this_month_minor: number;
  present_today: number;
  canteen_sales_today_minor: number;
  flagged_purchases_week: number;
}

export interface AuditEntry {
  id: number;
  action: string;
  entity: string;
  entity_id: string | null;
  before: unknown;
  after: unknown;
  reason: string | null;
  actor_name: string | null;
  created_at: string;
}
