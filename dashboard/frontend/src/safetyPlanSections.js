// Safety plan steps as the participant sees them in the app (same titles and
// numbering as lib/features/safety/screens/safety_plan_screen.dart). Returns
// [{title, lines}] for populated steps only. Step 3 people are usually entered
// without a phone, so a contact renders as "Name — phone" or just "Name".
const contactLine = (c) => {
  if (!c) return '';
  if (typeof c === 'string') return c.trim();
  const name = (c.name || '').trim();
  const phone = (c.phone || '').trim();
  return phone ? `${name} — ${phone}` : name;
};
const asLines = (v) => (Array.isArray(v) ? v : (v ? [v] : [])).map((x) => String(x).trim()).filter(Boolean);

export function safetyPlanSections(sp) {
  if (!sp) return [];
  const out = [];
  const push = (title, lines) => { if (lines.length) out.push({ title, lines }); };
  push('Step 1: My Warning Signs', asLines(sp.warningSigns));
  push('Step 2: My Coping Strategies', asLines(sp.copingStrategies));
  push('Step 3: People & Places for Distraction', [
    ...(sp.distractionContacts || []).map(contactLine).filter(Boolean),
    ...(sp.distractionPlaces || []).map(contactLine).filter(Boolean).map((p) => `Place: ${p}`),
  ]);
  push('Step 4: People I Can Ask for Help', (sp.supportContacts || []).map(contactLine).filter(Boolean));
  const step5 = [];
  if (sp.clinicianName) {
    let line = `Clinician: ${contactLine({ name: sp.clinicianName, phone: sp.clinicianPhone })}`;
    if (sp.clinicianErContact && sp.clinicianErContact !== 'N/a') line += ` (after-hours: ${sp.clinicianErContact})`;
    step5.push(line);
  }
  if (sp.localErName) step5.push(`Local ER: ${[sp.localErName, sp.localErPhone, sp.localErAddress].filter(Boolean).join(' — ')}`);
  if (sp.erServiceNumber) step5.push(`Emergency services: ${sp.erServiceNumber}`);
  push('Step 5: Professionals & Crisis Resources', step5);
  push('Step 6: Making My Environment Safe', asLines(sp.environmentSafety));
  push('Step 7: My Reasons for Living', asLines(sp.reasonsToLive));
  return out;
}
