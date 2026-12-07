// The dashboard must list the SAME safety plan steps the participant sees in
// the app (safety_plan_screen.dart) — Step 3 was missing until 2026-12-07.
import { safetyPlanSections } from './safetyPlanSections';

const FULL_PLAN = {
  warningSigns: ['Isolating from friends'],
  copingStrategies: ['Go for a walk'],
  distractionContacts: [{ name: 'Sam', phone: null }, { name: 'Alex', phone: '603-555-0100' }],
  distractionPlaces: [{ name: 'The library' }],
  supportContacts: [{ name: 'Mom', phone: '603-555-0101' }],
  clinicianName: 'Dr. Lee', clinicianPhone: '603-555-0102', clinicianErContact: 'N/a',
  localErName: 'DHMC ED', localErPhone: '603-650-5000', localErAddress: '1 Medical Center Dr',
  erServiceNumber: '911',
  environmentSafety: ['Lock up medication'],
  reasonsToLive: 'My dog & my sister',
};

test('all seven steps, app titles, app order', () => {
  expect(safetyPlanSections(FULL_PLAN).map((s) => s.title)).toEqual([
    'Step 1: My Warning Signs',
    'Step 2: My Coping Strategies',
    'Step 3: People & Places for Distraction',
    'Step 4: People I Can Ask for Help',
    'Step 5: Professionals & Crisis Resources',
    'Step 6: Making My Environment Safe',
    'Step 7: My Reasons for Living',
  ]);
});

test('Step 3 lists people (phone optional) then places', () => {
  const step3 = safetyPlanSections(FULL_PLAN).find((s) => s.title.startsWith('Step 3'));
  expect(step3.lines).toEqual(['Sam', 'Alex — 603-555-0100', 'Place: The library']);
});

test('Step 5 merges clinician, ER and emergency number; N/a after-hours hidden', () => {
  const step5 = safetyPlanSections(FULL_PLAN).find((s) => s.title.startsWith('Step 5'));
  expect(step5.lines).toEqual([
    'Clinician: Dr. Lee — 603-555-0102',
    'Local ER: DHMC ED — 603-650-5000 — 1 Medical Center Dr',
    'Emergency services: 911',
  ]);
});

test('empty steps omitted; null plan gives nothing', () => {
  expect(safetyPlanSections(null)).toEqual([]);
  expect(safetyPlanSections({ warningSigns: [''], distractionPlaces: [{ name: 'Park' }] })).toEqual([
    { title: 'Step 3: People & Places for Distraction', lines: ['Place: Park'] },
  ]);
});
