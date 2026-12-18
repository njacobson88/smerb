// NimhRecruitmentReport.js - NIMH Recruitment Milestone Report (RMR) numbers.
//
// Cumulative Total / Racial Minority / Hispanic counts from REDCap against the
// RMR target schedule, the exact table to type into the RMR for the pending
// period, and a draft comment. Admin only; read-only (nothing is written).

import React, { useState, useEffect, useCallback } from 'react';
import { Loader2, AlertCircle, Copy, Check, RefreshCw, ClipboardList } from 'lucide-react';
import { API_BASE_URL, authFetch } from './SocialScope';

const ym = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;
const thisMonth = () => ym(new Date());

// Same rule as the backend: the month whose boundary (a 1st) is nearest today.
// Before the 16th that is this month's 1st -> report the completed previous
// month; from the 16th on it is next month's 1st -> report this month to date.
const defaultReportMonth = () => {
  const now = new Date();
  const first = new Date(now.getFullYear(), now.getMonth(), 1);
  const nextFirst = new Date(now.getFullYear(), now.getMonth() + 1, 1);
  const day = 24 * 3600 * 1000;
  if ((now - first) / day < (nextFirst - now) / day) {
    return ym(new Date(now.getFullYear(), now.getMonth() - 1, 1));
  }
  return ym(now);
};

const fmtDate = (iso) => {
  if (!iso) return '';
  const [y, m, d] = iso.split('-').map(Number);
  return new Date(y, m - 1, d).toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric' });
};

const fmtMonth = (value, style = 'short') => {
  const [y, m] = value.split('-').map(Number);
  return new Date(y, m - 1, 1).toLocaleDateString('en-US', { month: style, year: 'numeric' });
};

const pct = (r) => (r === null || r === undefined ? '—' : `${Math.round(r * 100)}%`);

const ratioClass = (r) => {
  if (r === null || r === undefined) return 'text-gray-400';
  if (r >= 1) return 'text-green-700 font-semibold';
  if (r >= 0.75) return 'text-amber-700 font-semibold';
  return 'text-red-700 font-semibold';
};

const CopyButton = ({ text, label = 'Copy' }) => {
  const [done, setDone] = useState(false);
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(text);
      setDone(true);
      setTimeout(() => setDone(false), 1500);
    } catch (e) {
      console.error('copy failed', e);
    }
  };
  return (
    <button
      onClick={copy}
      className="inline-flex items-center px-2 py-1 text-xs rounded border border-gray-300 bg-white hover:bg-gray-50 text-gray-700"
      title="Copy to clipboard"
    >
      {done ? <Check size={14} className="mr-1 text-green-600" /> : <Copy size={14} className="mr-1" />}
      {done ? 'Copied' : label}
    </button>
  );
};

const NimhRecruitmentReport = () => {
  const [month, setMonth] = useState(defaultReportMonth());
  const [basis, setBasis] = useState('enrolled');
  const [report, setReport] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [comment, setComment] = useState('');

  const load = useCallback(async (refresh = false) => {
    setLoading(true);
    setError(null);
    try {
      const params = new URLSearchParams({ month, basis });
      if (refresh) params.set('refresh', 'true');
      const res = await authFetch(`${API_BASE_URL}/api/admin/reports/nimh-recruitment?${params}`);
      if (res.status === 403) {
        setError('Admin access is required for this report.');
        return;
      }
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        throw new Error(err.detail || `Request failed (${res.status})`);
      }
      const data = await res.json();
      setReport(data);
      setComment(data.comment || '');
    } catch (e) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  }, [month, basis]);

  useEffect(() => { load(); }, [load]);

  const entryTsv = report
    ? report.entryTable.map((e) => `${e.category}\t${e.target}\t${e.actual}`).join('\n')
    : '';

  return (
    <div className="space-y-6">
      <div className="bg-white rounded-lg shadow p-6">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <h2 className="text-xl font-semibold text-gray-800 flex items-center">
              <ClipboardList size={22} className="mr-2 text-blue-600" /> NIMH Recruitment Milestone Report
            </h2>
            <p className="text-sm text-gray-500 mt-1">
              MH141030 · cumulative recruitment from REDCap against the targets entered in the RMR on 12/08/2026.
              Read-only; nothing here changes any record.
            </p>
          </div>
          <div className="flex flex-wrap items-end gap-3">
            <label className="text-sm text-gray-700">
              <span className="block text-xs text-gray-500 mb-1">Report month</span>
              <input
                type="month"
                value={month}
                min="2026-08"
                max={thisMonth()}
                onChange={(e) => e.target.value && setMonth(e.target.value)}
                className="border border-gray-300 rounded px-2 py-1 text-sm"
              />
            </label>
            <label className="text-sm text-gray-700">
              <span className="block text-xs text-gray-500 mb-1">Count a participant from</span>
              <select
                value={basis}
                onChange={(e) => setBasis(e.target.value)}
                className="border border-gray-300 rounded px-2 py-1 text-sm"
              >
                <option value="enrolled">Intake interview date</option>
                <option value="started">Participation start date (basis of the 30/13/3 entered for 12/01/2026)</option>
              </select>
            </label>
            <button
              onClick={() => load(true)}
              className="inline-flex items-center px-3 py-1.5 text-sm rounded border border-gray-300 bg-white hover:bg-gray-50 text-gray-700"
              title="Re-read REDCap now"
            >
              <RefreshCw size={14} className="mr-1" /> Refresh
            </button>
          </div>
        </div>
      </div>

      {error && (
        <div className="bg-red-50 border border-red-200 rounded-lg p-4 flex items-start text-red-700">
          <AlertCircle size={18} className="mr-2 mt-0.5 flex-shrink-0" /> {error}
        </div>
      )}

      {loading && (
        <div className="flex items-center text-gray-500 py-8 justify-center">
          <Loader2 size={20} className="animate-spin mr-2" /> Reading REDCap…
        </div>
      )}

      {!loading && report && (
        <>
          {/* Summary tiles */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {report.entryTable.map((e) => (
              <div key={e.key} className="bg-white rounded-lg shadow p-5">
                <div className="text-sm text-gray-500">{e.category}</div>
                <div className="mt-1 flex items-baseline gap-2">
                  <span className="text-3xl font-bold text-gray-900">{e.actual}</span>
                  <span className="text-sm text-gray-500">of {e.target} target</span>
                </div>
                <div className={`text-sm mt-1 ${ratioClass(e.ratio)}`}>{pct(e.ratio)} of target</div>
              </div>
            ))}
          </div>

          {/* Entry table for the pending period */}
          <div className="bg-white rounded-lg shadow p-6">
            <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
              <h3 className="text-lg font-semibold text-gray-800">
                Enter in the RMR for the {fmtDate(report.pendingPeriod)} period
              </h3>
              <CopyButton text={entryTsv} label="Copy table" />
            </div>
            <p className="text-sm text-gray-500 mb-3">
              {fmtMonth(report.month, 'long')}{report.monthPartial ? ' to date' : ''}: {report.monthNew.total} new
              ({report.monthNew.racial} racial minority, {report.monthNew.hispanic} Hispanic).
              Cumulative actuals as of {fmtDate(report.asOf)}
              {report.basis === 'started' ? ' (participants whose participation has started)' : ' (participants who completed the intake interview)'}.
              {report.scheduledFuture > 0 && (
                <> {report.scheduledFuture} more {report.scheduledFuture === 1 ? 'has' : 'have'} enrolled and start later.</>
              )}
            </p>
            <table className="min-w-full text-sm">
              <thead>
                <tr className="text-left text-gray-500 border-b">
                  <th className="py-2 pr-4">Recruitment Category</th>
                  <th className="py-2 pr-4">Current Target (Cumulative)</th>
                  <th className="py-2 pr-4">Actual (Cumulative)</th>
                  <th className="py-2 pr-4">Actual to Target Ratio</th>
                </tr>
              </thead>
              <tbody>
                {report.entryTable.map((e) => (
                  <tr key={e.key} className="border-b last:border-0">
                    <td className="py-2 pr-4 font-medium text-gray-800">{e.category}</td>
                    <td className="py-2 pr-4 text-gray-700">{e.target}</td>
                    <td className="py-2 pr-4 text-gray-900 font-semibold text-lg">
                      {e.actual} <CopyButton text={String(e.actual)} label="" />
                    </td>
                    <td className={`py-2 pr-4 ${ratioClass(e.ratio)}`}>{pct(e.ratio)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
            <div className="text-xs text-gray-500 mt-3">
              Other basis ({report.basis === 'started' ? 'intake interview' : 'participation start'}):
              {' '}{report.cumulativeOtherBasis.total} total, {report.cumulativeOtherBasis.racial} racial minority,
              {' '}{report.cumulativeOtherBasis.hispanic} Hispanic.
              {(report.cumulative.raceUnknown > 0 || report.cumulative.ethnicityUnknown > 0) && (
                <> Declined to report: {report.cumulative.raceUnknown} race, {report.cumulative.ethnicityUnknown} ethnicity (counted in Total only).</>
              )}
            </div>
          </div>

          {/* Comment */}
          <div className="bg-white rounded-lg shadow p-6">
            <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
              <h3 className="text-lg font-semibold text-gray-800">Draft comment for the RMR</h3>
              <CopyButton text={comment} label="Copy comment" />
            </div>
            <textarea
              value={comment}
              onChange={(e) => setComment(e.target.value)}
              rows={7}
              className="w-full border border-gray-300 rounded p-3 text-sm text-gray-800"
            />
            <p className="text-xs text-gray-500 mt-2">
              Describes {fmtMonth(report.month, 'long')}{report.monthPartial ? ' so far' : ''} from REDCap data. Edit freely before pasting; it is not saved anywhere.
            </p>
          </div>

          {/* Monthly pattern */}
          <div className="bg-white rounded-lg shadow p-6">
            <h3 className="text-lg font-semibold text-gray-800 mb-3">New recruits by month</h3>
            <table className="min-w-full text-sm">
              <thead>
                <tr className="text-left text-gray-500 border-b">
                  <th className="py-2 pr-4">Month</th>
                  <th className="py-2 pr-4">New total</th>
                  <th className="py-2 pr-4">New racial minority</th>
                  <th className="py-2 pr-4">New Hispanic</th>
                  <th className="py-2 pr-4">Cumulative total</th>
                </tr>
              </thead>
              <tbody>
                {report.monthly.map((m) => (
                  <tr key={m.month} className="border-b last:border-0">
                    <td className="py-2 pr-4 text-gray-800">{fmtMonth(m.month)}{m.partial ? ' (to date)' : ''}</td>
                    <td className="py-2 pr-4">{m.new.total}</td>
                    <td className="py-2 pr-4">{m.new.racial}</td>
                    <td className="py-2 pr-4">{m.new.hispanic}</td>
                    <td className="py-2 pr-4 text-gray-700">{m.cumulative.total}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {/* Full milestone schedule */}
          <div className="bg-white rounded-lg shadow p-6">
            <h3 className="text-lg font-semibold text-gray-800 mb-1">Milestone schedule</h3>
            <p className="text-sm text-gray-500 mb-3">
              Past periods show the cumulative actual as of that period date (and what was entered in the RMR, where known).
              The highlighted row is the period NIMH is waiting on; its actual is as of {fmtDate(report.asOf)}.
            </p>
            <div className="overflow-x-auto">
              <table className="min-w-full text-sm">
                <thead>
                  <tr className="text-left text-gray-500 border-b">
                    <th className="py-2 pr-3">Period</th>
                    <th className="py-2 pr-3">Total target</th>
                    <th className="py-2 pr-3">Total actual</th>
                    <th className="py-2 pr-3">Racial target</th>
                    <th className="py-2 pr-3">Racial actual</th>
                    <th className="py-2 pr-3">Hispanic target</th>
                    <th className="py-2 pr-3">Hispanic actual</th>
                    <th className="py-2 pr-3">Entered in RMR</th>
                  </tr>
                </thead>
                <tbody>
                  {report.periods.map((p) => (
                    <tr
                      key={p.period}
                      className={`border-b last:border-0 ${p.kind === 'pending' ? 'bg-blue-50' : p.kind === 'future' ? 'text-gray-400' : ''}`}
                    >
                      <td className="py-1.5 pr-3 whitespace-nowrap">{p.period}{p.kind === 'pending' ? ' (pending)' : ''}</td>
                      <td className="py-1.5 pr-3">{p.targets.total}</td>
                      <td className="py-1.5 pr-3">
                        {p.actuals ? <>{p.actuals.total} <span className={`text-xs ${ratioClass(p.ratios.total)}`}>{pct(p.ratios.total)}</span></> : ''}
                      </td>
                      <td className="py-1.5 pr-3">{p.targets.racial}</td>
                      <td className="py-1.5 pr-3">
                        {p.actuals ? <>{p.actuals.racial} <span className={`text-xs ${ratioClass(p.ratios.racial)}`}>{pct(p.ratios.racial)}</span></> : ''}
                      </td>
                      <td className="py-1.5 pr-3">{p.targets.hispanic}</td>
                      <td className="py-1.5 pr-3">
                        {p.actuals ? <>{p.actuals.hispanic} <span className={`text-xs ${ratioClass(p.ratios.hispanic)}`}>{pct(p.ratios.hispanic)}</span></> : ''}
                      </td>
                      <td className="py-1.5 pr-3 text-gray-600 whitespace-nowrap">
                        {p.entered ? `${p.entered.total} / ${p.entered.racial} / ${p.entered.hispanic}` : ''}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>

          <div className="text-xs text-gray-500">
            Rules: {report.definitions.racial}; {report.definitions.hispanic}. Started = {report.definitions.started};
            enrolled = {report.definitions.enrolled}. REDCap read {report.fetchedAt ? `at ${report.fetchedAt}` : 'from cache'}.
          </div>
        </>
      )}
    </div>
  );
};

export default NimhRecruitmentReport;
