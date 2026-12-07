import { describe, expect, it } from 'vitest';
import { computeFamilyBill, DEFAULT_POLICY, type ChargeInput, type SiblingInput, type SiblingPolicy } from '../src/domain/siblingDiscount.js';

const RS = (n: number) => n * 100; // rupees -> paisa

const tuition = (rs: number, scholarshipPercent?: number): ChargeInput => ({
  feeTypeId: 'tuition', feeTypeName: 'Tuition fee', amountMinor: RS(rs), siblingDiscountApplies: true, scholarshipPercent,
});
const transport = (rs: number): ChargeInput => ({
  feeTypeId: 'transport', feeTypeName: 'Transport fee', amountMinor: RS(rs), siblingDiscountApplies: false,
});

const kid = (id: string, dob: string, charges = [tuition(10_000)], extra: Partial<SiblingInput> = {}): SiblingInput => ({
  studentId: id, name: id, dateOfBirth: dob, admissionNo: `A-${id}`, status: 'active', charges, ...extra,
});

const policy = (p: Partial<SiblingPolicy> = {}): SiblingPolicy => ({ ...DEFAULT_POLICY, ...p });

const byId = (bill: ReturnType<typeof computeFamilyBill>) => Object.fromEntries(bill.students.map((s) => [s.studentId, s]));

describe('sibling discount – defaults (eldest full, 15% each)', () => {
  const family = [kid('bilal', '2019-01-20'), kid('ahmed', '2012-03-14'), kid('sara', '2015-07-02')];

  it('eldest pays full and every younger sibling gets 15%', () => {
    const bill = computeFamilyBill(family);
    const s = byId(bill);
    expect(s.ahmed.siblingPosition).toBe(1);
    expect(s.ahmed.totalMinor).toBe(RS(10_000));
    expect(s.sara.siblingPosition).toBe(2);
    expect(s.sara.totalMinor).toBe(RS(8_500));
    expect(s.bilal.siblingPosition).toBe(3);
    expect(s.bilal.totalMinor).toBe(RS(8_500));
    expect(bill.totalMinor).toBe(RS(27_000));
    expect(bill.savedMinor).toBe(RS(3_000));
  });

  it('writes a clear discount line on the voucher', () => {
    const s = byId(computeFamilyBill(family));
    expect(s.sara.lines).toContainEqual({
      kind: 'sibling_discount', feeTypeId: 'tuition',
      description: 'Sibling discount – 2nd child, 15% (Tuition fee)', amountMinor: -RS(1_500),
    });
    expect(s.ahmed.lines.filter((l) => l.kind !== 'charge')).toEqual([]);
  });

  it('a single child gets no discount', () => {
    expect(computeFamilyBill([kid('only', '2014-01-01')]).totalMinor).toBe(RS(10_000));
  });

  it('when the eldest leaves, the next child becomes the full-fee payer', () => {
    const bill = computeFamilyBill([
      kid('ahmed', '2012-03-14', [tuition(10_000)], { status: 'graduated' }),
      kid('sara', '2015-07-02'),
      kid('bilal', '2019-01-20'),
    ]);
    const s = byId(bill);
    expect(s.ahmed).toBeUndefined();
    expect(s.sara.siblingPosition).toBe(1);
    expect(s.sara.totalMinor).toBe(RS(10_000));
    expect(s.bilal.totalMinor).toBe(RS(8_500));
  });

  it('twins: lower admission number counts as elder', () => {
    const bill = computeFamilyBill([
      kid('twinB', '2016-05-05', [tuition(10_000)], { admissionNo: 'A-1010' }),
      kid('twinA', '2016-05-05', [tuition(10_000)], { admissionNo: 'A-1009' }),
    ]);
    expect(byId(bill).twinA.siblingPosition).toBe(1);
  });

  it('admission numbers compare numerically (A-9 before A-10)', () => {
    const bill = computeFamilyBill([
      kid('ten', '2016-05-05', [tuition(10_000)], { admissionNo: 'A-10' }),
      kid('nine', '2016-05-05', [tuition(10_000)], { admissionNo: 'A-9' }),
    ]);
    expect(byId(bill).nine.siblingPosition).toBe(1);
  });

  it('only applies to fee types marked for sibling discount (transport excluded)', () => {
    const bill = computeFamilyBill([
      kid('elder', '2012-01-01'),
      kid('younger', '2015-01-01', [tuition(10_000), transport(3_000)]),
    ]);
    expect(byId(bill).younger.totalMinor).toBe(RS(8_500 + 3_000));
  });
});

describe('sibling discount – adjustable settings', () => {
  const three = [kid('a', '2010-01-01'), kid('b', '2012-01-01'), kid('c', '2014-01-01'), kid('d', '2016-01-01')];

  it('school can change the default (e.g. 10%)', () => {
    const s = byId(computeFamilyBill(three, policy({ defaultValue: 10 })));
    expect(s.b.totalMinor).toBe(RS(9_000));
    expect(s.d.totalMinor).toBe(RS(9_000));
  });

  it('per-position values; the last value repeats for later children', () => {
    const s = byId(computeFamilyBill(three, policy({ positionValues: [15, 20] })));
    expect(s.a.totalMinor).toBe(RS(10_000));
    expect(s.b.totalMinor).toBe(RS(8_500));
    expect(s.c.totalMinor).toBe(RS(8_000));
    expect(s.d.totalMinor).toBe(RS(8_000));
  });

  it('family override beats the school policy (e.g. staff children 25%)', () => {
    const s = byId(computeFamilyBill(three, policy({ positionValues: [15, 20] }), 25));
    expect(s.a.totalMinor).toBe(RS(10_000));
    expect(s.b.totalMinor).toBe(RS(7_500));
    expect(s.d.totalMinor).toBe(RS(7_500));
  });

  it('family override of 0 means no sibling discount for that family', () => {
    expect(computeFamilyBill(three, policy(), 0).savedMinor).toBe(0);
  });

  it('disabled policy gives no discount', () => {
    expect(computeFamilyBill(three, policy({ enabled: false })).savedMinor).toBe(0);
  });

  it('fixed amount per child, spread across eligible fee lines', () => {
    const lab = { feeTypeId: 'lab', feeTypeName: 'Lab fee', amountMinor: RS(2_000), siblingDiscountApplies: true };
    const bill = computeFamilyBill(
      [kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(8_000), lab])],
      policy({ valueType: 'fixed', defaultValue: RS(1_000) }),
    );
    const b = byId(bill).b;
    expect(b.siblingDiscountMinor).toBe(RS(1_000));
    expect(b.lines.filter((l) => l.kind === 'sibling_discount').map((l) => l.amountMinor)).toEqual([-RS(800), -RS(200)]);
  });

  it('fixed amount never exceeds the fee', () => {
    const bill = computeFamilyBill(
      [kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(500)])],
      policy({ valueType: 'fixed', defaultValue: RS(1_000) }),
    );
    expect(byId(bill).b.totalMinor).toBe(0);
  });

  it('highest_fee rule: the child with the highest fee pays full', () => {
    const bill = computeFamilyBill(
      [kid('elderCheap', '2010-01-01', [tuition(6_000)]), kid('youngerDear', '2014-01-01', [tuition(12_000)])],
      policy({ fullFeeRule: 'highest_fee' }),
    );
    const s = byId(bill);
    expect(s.youngerDear.siblingPosition).toBe(1);
    expect(s.youngerDear.totalMinor).toBe(RS(12_000));
    expect(s.elderCheap.totalMinor).toBe(RS(5_100));
  });

  it('rounds discounts to whole rupees by default', () => {
    const bill = computeFamilyBill([kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(3_333)])]);
    // 15% of 3,333 = 499.95 -> 500
    expect(byId(bill).b.siblingDiscountMinor).toBe(RS(500));
  });
});

describe('sibling discount + scholarship', () => {
  it('cap: combined discount limited to max (50%), scholarship never cut', () => {
    const bill = computeFamilyBill([kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(10_000, 40)])]);
    const b = byId(bill).b;
    expect(b.scholarshipMinor).toBe(RS(4_000));
    expect(b.siblingDiscountMinor).toBe(RS(1_000)); // reduced from 1,500 to stay at 50%
    expect(b.totalMinor).toBe(RS(5_000));
  });

  it('cap: a scholarship above the cap stays, sibling discount becomes zero', () => {
    const b = byId(computeFamilyBill([kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(10_000, 75)])])).b;
    expect(b.scholarshipMinor).toBe(RS(7_500));
    expect(b.siblingDiscountMinor).toBe(0);
  });

  it('greater: only the bigger discount applies', () => {
    const p = policy({ stackingRule: 'greater' });
    const small = byId(computeFamilyBill([kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(10_000, 10)])], p)).b;
    expect(small.scholarshipMinor).toBe(0);
    expect(small.siblingDiscountMinor).toBe(RS(1_500));
    const big = byId(computeFamilyBill([kid('a', '2010-01-01'), kid('b', '2012-01-01', [tuition(10_000, 30)])], p)).b;
    expect(big.scholarshipMinor).toBe(RS(3_000));
    expect(big.siblingDiscountMinor).toBe(0);
  });

  it('the full-fee child can still have a scholarship', () => {
    const a = byId(computeFamilyBill([kid('a', '2010-01-01', [tuition(10_000, 20)]), kid('b', '2012-01-01')])).a;
    expect(a.siblingPosition).toBe(1);
    expect(a.totalMinor).toBe(RS(8_000));
  });
});
