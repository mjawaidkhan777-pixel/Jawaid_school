/**
 * Sibling discount engine (pure, no I/O).
 *
 * Rules:
 *  - Only ACTIVE students in a family count as siblings.
 *  - One child pays full fee (position 1). Who that is depends on `fullFeeRule`:
 *      eldest_by_age: earliest date of birth (twins: lower admission number first)
 *      highest_fee:   highest discount-eligible fee total (ties: eldest first)
 *  - Every other child gets the discount. The value is, in order of precedence:
 *      family override  ->  positionValues[position-2] (last entry repeats)  ->  defaultValue
 *  - The discount only touches fee lines whose fee type has siblingDiscountApplies.
 *  - Scholarships combine with the sibling discount per `stackingRule`:
 *      cap:     scholarship + sibling, but sibling is reduced so the combined total
 *               does not exceed maxCombinedPercent (a scholarship alone is never cut)
 *      greater: only the larger of the two is applied
 *  - Discounts are rounded to `roundingUnitMinor` (default 100 = whole rupees).
 */

export type FullFeeRule = 'eldest_by_age' | 'highest_fee';
export type StackingRule = 'cap' | 'greater';

export interface SiblingPolicy {
  id?: string;
  enabled: boolean;
  valueType: 'percent' | 'fixed';
  defaultValue: number; // percent (15) or minor units for fixed
  positionValues: number[]; // [2nd, 3rd, 4th+...]
  fullFeeRule: FullFeeRule;
  stackingRule: StackingRule;
  maxCombinedPercent: number;
  roundingUnitMinor: number;
}

export const DEFAULT_POLICY: SiblingPolicy = {
  enabled: true,
  valueType: 'percent',
  defaultValue: 15,
  positionValues: [],
  fullFeeRule: 'eldest_by_age',
  stackingRule: 'cap',
  maxCombinedPercent: 50,
  roundingUnitMinor: 100,
};

export interface ChargeInput {
  feeTypeId: string;
  feeTypeName: string;
  amountMinor: number;
  siblingDiscountApplies: boolean;
  scholarshipPercent?: number; // 0..100
}

export interface SiblingInput {
  studentId: string;
  name: string;
  dateOfBirth: string; // YYYY-MM-DD
  admissionNo: string;
  status: 'active' | 'left' | 'graduated';
  charges: ChargeInput[];
}

export interface InvoiceLine {
  kind: 'charge' | 'sibling_discount' | 'scholarship';
  feeTypeId: string;
  description: string;
  amountMinor: number; // negative for discounts
}

export interface StudentBill {
  studentId: string;
  name: string;
  siblingPosition: number; // 1 = full fee payer
  discountValue: number; // value applied (percent or fixed), 0 for position 1
  lines: InvoiceLine[];
  grossMinor: number;
  siblingDiscountMinor: number;
  scholarshipMinor: number;
  totalMinor: number;
}

export interface FamilyBill {
  students: StudentBill[];
  grossMinor: number;
  totalMinor: number;
  savedMinor: number;
}

const ordinal = (n: number) => {
  const s = ['th', 'st', 'nd', 'rd'];
  const v = n % 100;
  return n + (s[(v - 20) % 10] || s[v] || s[0]);
};

function roundTo(value: number, unit: number): number {
  if (unit <= 1) return Math.round(value);
  return Math.round(value / unit) * unit;
}

function compareAdmission(a: string, b: string): number {
  return a.localeCompare(b, undefined, { numeric: true });
}

function eligibleTotal(s: SiblingInput): number {
  return s.charges.filter((c) => c.siblingDiscountApplies).reduce((t, c) => t + c.amountMinor, 0);
}

/** Returns active siblings in billing order: index 0 pays full fee. */
export function orderSiblings(siblings: SiblingInput[], rule: FullFeeRule): SiblingInput[] {
  const active = siblings.filter((s) => s.status === 'active');
  const byAge = (a: SiblingInput, b: SiblingInput) =>
    a.dateOfBirth.localeCompare(b.dateOfBirth) || compareAdmission(a.admissionNo, b.admissionNo);
  if (rule === 'eldest_by_age') return [...active].sort(byAge);
  return [...active].sort((a, b) => eligibleTotal(b) - eligibleTotal(a) || byAge(a, b));
}

export function discountValueForPosition(
  position: number,
  policy: SiblingPolicy,
  familyOverride?: number | null,
): number {
  if (position <= 1 || !policy.enabled) return 0;
  if (familyOverride !== undefined && familyOverride !== null) return familyOverride;
  if (policy.positionValues.length > 0) {
    const idx = Math.min(position - 2, policy.positionValues.length - 1);
    return policy.positionValues[idx];
  }
  return policy.defaultValue;
}

export function computeFamilyBill(
  siblings: SiblingInput[],
  policy: SiblingPolicy = DEFAULT_POLICY,
  familyOverride?: number | null,
): FamilyBill {
  const ordered = orderSiblings(siblings, policy.fullFeeRule);

  const students = ordered.map((s, i): StudentBill => {
    const position = i + 1;
    const value = discountValueForPosition(position, policy, familyOverride);
    const lines: InvoiceLine[] = [];
    let gross = 0;
    let sibTotal = 0;
    let scholTotal = 0;

    // Raw sibling discount per eligible line, before stacking rules.
    const eligible = s.charges.filter((c) => c.siblingDiscountApplies && c.amountMinor > 0);
    const eligibleSum = eligible.reduce((t, c) => t + c.amountMinor, 0);
    const rawSibling = new Map<ChargeInput, number>();
    if (value > 0 && eligibleSum > 0) {
      if (policy.valueType === 'percent') {
        for (const c of eligible) rawSibling.set(c, (c.amountMinor * Math.min(value, 100)) / 100);
      } else {
        // Fixed amount per child, spread across eligible lines pro rata, capped at their total.
        const fixed = Math.min(value, eligibleSum);
        for (const c of eligible) rawSibling.set(c, (fixed * c.amountMinor) / eligibleSum);
      }
    }

    for (const c of s.charges) {
      gross += c.amountMinor;
      lines.push({ kind: 'charge', feeTypeId: c.feeTypeId, description: c.feeTypeName, amountMinor: c.amountMinor });

      const schol = c.scholarshipPercent ? (c.amountMinor * Math.min(c.scholarshipPercent, 100)) / 100 : 0;
      let sib = rawSibling.get(c) ?? 0;
      let scholApplied = schol;

      if (sib > 0 && schol > 0) {
        if (policy.stackingRule === 'greater') {
          if (sib >= schol) scholApplied = 0;
          else sib = 0;
        } else {
          const cap = Math.max(schol, (c.amountMinor * policy.maxCombinedPercent) / 100);
          sib = Math.max(0, Math.min(sib, cap - schol));
        }
      }

      const scholRounded = roundTo(scholApplied, policy.roundingUnitMinor);
      // Never discount below zero after rounding.
      const sibRounded = Math.min(roundTo(sib, policy.roundingUnitMinor), c.amountMinor - scholRounded);

      if (scholRounded > 0) {
        lines.push({
          kind: 'scholarship',
          feeTypeId: c.feeTypeId,
          description: `Scholarship ${c.scholarshipPercent}% (${c.feeTypeName})`,
          amountMinor: -scholRounded,
        });
        scholTotal += scholRounded;
      }
      if (sibRounded > 0) {
        const label =
          policy.valueType === 'percent' ? `${value}%` : 'fixed';
        lines.push({
          kind: 'sibling_discount',
          feeTypeId: c.feeTypeId,
          description: `Sibling discount – ${ordinal(position)} child, ${label} (${c.feeTypeName})`,
          amountMinor: -sibRounded,
        });
        sibTotal += sibRounded;
      }
    }

    return {
      studentId: s.studentId,
      name: s.name,
      siblingPosition: position,
      discountValue: value,
      lines,
      grossMinor: gross,
      siblingDiscountMinor: sibTotal,
      scholarshipMinor: scholTotal,
      totalMinor: gross - sibTotal - scholTotal,
    };
  });

  const grossMinor = students.reduce((t, s) => t + s.grossMinor, 0);
  const totalMinor = students.reduce((t, s) => t + s.totalMinor, 0);
  return { students, grossMinor, totalMinor, savedMinor: grossMinor - totalMinor };
}
