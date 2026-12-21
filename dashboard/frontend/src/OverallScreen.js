// OverallScreen.js - All Participants Daily Overview

import React, { useState, useEffect, useCallback, useMemo } from 'react';
import {
  User, Camera, FileText, CheckCircle, XCircle, AlertTriangle,
  ChevronLeft, ChevronRight, Loader2, ArrowUpDown
} from 'lucide-react';
import { API_BASE_URL, authFetch } from './SocialScope';
import { SiTrendBadge } from './SiTrendScreen';

// Color constants for status indicators
const COLORS = {
  green: "#006164",
  lightGreen: "#57C4AD",
  orange: "#EDA247",
  red: "#DB4325",
  gray: "#9CA3AF",
};

// Thresholds for status coloring
const THRESHOLDS = {
  screenshots: { good: 50, low: 10 },
  checkins: { good: 2, low: 1 },
};

// Status indicator for screenshots
const ScreenshotStatus = ({ count }) => {
  let color = COLORS.gray;
  if (count >= THRESHOLDS.screenshots.good) color = COLORS.green;
  else if (count >= THRESHOLDS.screenshots.low) color = COLORS.orange;
  else if (count > 0) color = COLORS.red;

  return (
    <div className="flex items-center space-x-1" title={`${count} screenshots`}>
      <Camera size={16} color={color} />
      <span style={{ color }} className="text-xs font-medium">{count}</span>
    </div>
  );
};

// Status indicator for check-ins
const CheckinStatus = ({ count, total = 3 }) => {
  let Icon = XCircle;
  let color = COLORS.red;

  if (count >= total) {
    Icon = CheckCircle;
    color = COLORS.green;
  } else if (count >= total - 1) {
    Icon = CheckCircle;
    color = COLORS.lightGreen;
  } else if (count > 0) {
    Icon = CheckCircle;
    color = COLORS.orange;
  }

  return (
    <div className="flex items-center" title={`${count}/${total} check-ins`}>
      <Icon size={18} color={color} />
    </div>
  );
};

// Safety alert indicator
const SafetyAlertIndicator = ({ count }) => {
  if (count === 0) return null;

  return (
    <div className="flex items-center" title={`${count} safety alert(s)`}>
      <AlertTriangle size={16} color={COLORS.red} fill={COLORS.red} />
    </div>
  );
};

// Crisis indicator - prominent red flag for "Yes" to crisis question
const CrisisIndicator = ({ crisis }) => {
  if (!crisis) return null;

  return (
    <div
      className="flex items-center bg-red-100 px-1 py-0.5 rounded animate-pulse"
      title="Participant indicated 'Yes' to crisis question"
    >
      <AlertTriangle size={14} color={COLORS.red} />
      <span className="text-xs font-bold text-red-700 ml-0.5">CRISIS</span>
    </div>
  );
};

// Platform screenshot indicators
const PlatformIndicator = ({ platform, count, color }) => {
  if (count === 0) return <span className="text-gray-300">—</span>;

  return (
    <div className="flex items-center justify-center" title={`${count} ${platform} screenshots`}>
      <span style={{ color }} className="text-xs font-medium">{count}</span>
    </div>
  );
};

// Compliance pill
const CompliancePill = ({ value }) => {
  // null = nothing expected in this window (not started yet, past day 90, or
  // no start date) — shown as a dash, not as 0%.
  if (value === null || value === undefined) {
    return (
      <div className="px-3 py-1 rounded-full text-gray-500 text-sm font-bold text-center bg-gray-100"
           style={{ minWidth: '50px' }} title="No check-ins expected in this window (not in the study period)">
        —
      </div>
    );
  }
  const pct = Math.min(100, Math.max(0, value));
  let bg = COLORS.red;
  if (pct >= 80) bg = COLORS.green;
  else if (pct >= 50) bg = COLORS.orange;

  return (
    <div
      className="px-3 py-1 rounded-full text-white text-sm font-bold text-center"
      style={{ backgroundColor: bg, minWidth: '50px' }}
      title={`${pct}% compliance`}
    >
      {pct}%
    </div>
  );
};


// HTML page uploads are expected to lag screenshots by hours, not days. Flag a
// participant whose screenshots are current but whose last HTML upload is more
// than 2 days older (or absent) — the stalled-queue signature of app 1.0.23/24.
function htmlStall(p) {
  if (!p || !p.lastScreenshotAt) return false;
  const shot = Date.parse(p.lastScreenshotAt);
  if (Number.isNaN(shot)) return false;
  if (Date.now() - shot > 2 * 86400000) return false; // not actively capturing: nothing to compare
  if (!p.lastHtmlCaptureAt) return true;
  const html = Date.parse(p.lastHtmlCaptureAt);
  return !Number.isNaN(html) && shot - html > 2 * 86400000;
}

// Screenshot IMAGES are expected to follow their event documents within the
// same sync cycle. Flag a participant whose screenshot events are current but
// whose last image upload is more than a day older (or absent) with a real
// backlog — the signature of 963177422 (2026-11-12 → 11-25: the phone's sign-in
// had lapsed, every image reached Storage, no event document was ever written,
// and the dashboard counted the empty documents as screenshots).
function screenshotStall(p) {
  if (!p || !p.lastScreenshotAt) return false;
  const shot = Date.parse(p.lastScreenshotAt);
  if (Number.isNaN(shot)) return false;
  if (Date.now() - shot > 2 * 86400000) return false; // not actively capturing: nothing to compare
  if ((p.screenshotsWithoutImage || 0) < 20) return false;
  if (!p.lastScreenshotImageAt) return true;
  const img = Date.parse(p.lastScreenshotImageAt);
  return !Number.isNaN(img) && shot - img > 86400000;
}

const OverallScreen = ({ goToParticipantView, goToDayView, setParticipantList, goToSiTrend }) => {
  const [weekOffset, setWeekOffset] = useState(0);
  const [participants, setParticipants] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [page, setPage] = useState(1);
  const [pagination, setPagination] = useState({ total: 0, total_pages: 1, page_size: 25 });
  const [testCount, setTestCount] = useState(0);
  const [realCount, setRealCount] = useState(null);
  // Study-wide figures over EVERY real participant (all pages), from the backend.
  // Summing the 25 rows on the current page undercounted once enrollment passed 25.
  const [summary, setSummary] = useState(null);
  const [cacheInfo, setCacheInfo] = useState({ fromCache: false, refreshedAt: null, message: null });
  const [refreshingCache, setRefreshingCache] = useState(false);
  const [cacheMessage, setCacheMessage] = useState(null);
  const [sortBy, setSortBy] = useState('compliance'); // 'compliance', 'reddit', 'twitter', 'id'
  const [sortDirection, setSortDirection] = useState('desc'); // 'asc' or 'desc'

  // Sort participants with inactive always at bottom
  const sortedParticipants = useMemo(() => {
    if (!participants.length) return [];

    const sorted = [...participants].sort((a, b) => {
      // Inactive participants always go to the bottom
      if (a.is_active !== b.is_active) {
        return a.is_active ? -1 : 1;
      }

      // Within the same active/inactive group, sort by selected criteria
      let aVal, bVal;
      switch (sortBy) {
        case 'compliance':
          aVal = a.overallCompliance || 0;
          bVal = b.overallCompliance || 0;
          break;
        case 'reddit':
          aVal = a.weeklyReddit || 0;
          bVal = b.weeklyReddit || 0;
          break;
        case 'twitter':
          aVal = a.weeklyTwitter || 0;
          bVal = b.weeklyTwitter || 0;
          break;
        case 'id':
          aVal = a.id || '';
          bVal = b.id || '';
          // String comparison for IDs
          if (sortDirection === 'asc') {
            return aVal.localeCompare(bVal);
          } else {
            return bVal.localeCompare(aVal);
          }
        default:
          aVal = a.overallCompliance || 0;
          bVal = b.overallCompliance || 0;
      }

      // Numeric comparison
      if (sortDirection === 'asc') {
        return aVal - bVal;
      } else {
        return bVal - aVal;
      }
    });

    return sorted;
  }, [participants, sortBy, sortDirection]);

  // Handle sort change
  const handleSortChange = (newSortBy) => {
    // Sorting is now applied server-side across the FULL set, so jump back to
    // page 1 to show the true top of the newly-sorted list (not the current page).
    setPage(1);
    if (newSortBy === sortBy) {
      // Toggle direction if same column
      setSortDirection(sortDirection === 'asc' ? 'desc' : 'asc');
    } else {
      setSortBy(newSortBy);
      // Default to descending for numeric, ascending for ID
      setSortDirection(newSortBy === 'id' ? 'asc' : 'desc');
    }
  };

  // Date formatting helpers
  const formatYMD = useCallback((d) => {
    const yy = d.getFullYear();
    const mm = String(d.getMonth() + 1).padStart(2, "0");
    const dd = String(d.getDate()).padStart(2, "0");
    return `${yy}-${mm}-${dd}`;
  }, []);

  // Calculate week date range
  const getWeekDateRange = useCallback((offset = 0) => {
    const today = new Date();
    const endDate = new Date(today);
    endDate.setDate(today.getDate() - offset * 7); // Include today

    const startDate = new Date(endDate);
    startDate.setDate(endDate.getDate() - 6);

    return {
      startDate: formatYMD(startDate),
      endDate: formatYMD(endDate),
    };
  }, [formatYMD]);

  // Fetch participant data
  const fetchData = useCallback(async () => {
    setLoading(true);
    setError(null);

    const { startDate, endDate } = getWeekDateRange(weekOffset);

    try {
      const response = await authFetch(
        `${API_BASE_URL}/api/overall_status?start_date=${startDate}&end_date=${endDate}&page=${page}&page_size=25` +
        `&sort_by=${sortBy}&sort_dir=${sortDirection}`
      );

      if (!response.ok) {
        const errData = await response.json().catch(() => ({}));
        throw new Error(errData.detail || `Server responded with ${response.status}`);
      }

      const data = await response.json();
      // Handle paginated response
      const participantData = data.participants || data;
      setParticipants(participantData);
      if (data.pagination) {
        setPagination(data.pagination);
        setTestCount(data.test_participant_count || 0);
        setRealCount(data.real_participant_count ?? null);
      }
      setSummary(data.summary || null);
      if (data.cache) {
        setCacheInfo(data.cache);
      }
      setParticipantList(participantData.map(p => p.id));
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }, [weekOffset, page, sortBy, sortDirection, getWeekDateRange, setParticipantList]);

  // Manual cache refresh with double confirmation
  const handleRefreshCache = async () => {
    const firstConfirm = window.confirm(
      'Refresh the dashboard cache?\n\n' +
      'This will recompute statistics for all participants from the last 14 days.\n' +
      'This may take 1-2 minutes and incurs Firestore read costs.'
    );
    if (!firstConfirm) return;

    const secondConfirm = window.confirm(
      'Are you sure?\n\n' +
      'Click OK to start the cache refresh.\n' +
      'The page will reload automatically when complete.'
    );
    if (!secondConfirm) return;

    setRefreshingCache(true);
    setCacheMessage(null);

    try {
      const response = await authFetch(`${API_BASE_URL}/api/admin/refresh-cache`, {
        method: 'POST',
      });

      if (!response.ok) {
        const errData = await response.json().catch(() => ({}));
        throw new Error(errData.detail || 'Failed to refresh cache');
      }

      const data = await response.json();
      setCacheMessage(`Cache refreshed! ${data.participantCount} participants updated.`);

      // Reload data after short delay
      setTimeout(() => {
        fetchData();
        setCacheMessage(null);
      }, 1500);
    } catch (err) {
      setCacheMessage(`Error: ${err.message}`);
    } finally {
      setRefreshingCache(false);
    }
  };

  useEffect(() => {
    fetchData();
  }, [fetchData]);

  // Reset to page 1 when week changes
  useEffect(() => {
    setPage(1);
  }, [weekOffset]);

  // Update participant list when sorting changes (for navigation order)
  useEffect(() => {
    if (sortedParticipants.length > 0) {
      setParticipantList(sortedParticipants.map(p => p.id));
    }
  }, [sortedParticipants, setParticipantList]);

  // Generate day headers for the week
  const { startDate } = getWeekDateRange(weekOffset);
  const [y, m, d] = startDate.split('-').map(Number);
  const start = new Date(y, m - 1, d);
  const dayHeaders = Array.from({ length: 7 }, (_, i) => {
    const day = new Date(start);
    day.setDate(start.getDate() + i);
    return {
      isoDate: formatYMD(day),
      dayOfWeek: day.toLocaleDateString('en-US', { weekday: 'short' }),
      dayOfMonth: day.getDate(),
    };
  });

  // Calculate average compliance
  // Test accounts are shown in the roster (pinned to the bottom) but must never
  // affect the study-wide figures.
  const realParticipants = participants.filter(p => !p.is_test_participant);
  // Fallback when the summary is missing: pooled over this page's rows.
  const pageRows = realParticipants.filter(p => (p.complianceExpected || 0) > 0);
  const pageExpected = pageRows.reduce((sum, p) => sum + (p.complianceExpected || 0), 0);
  const pageCompleted = pageRows.reduce((sum, p) => sum + (p.complianceCompleted || 0), 0);
  const pageAvgCompliance = pageExpected > 0 ? Math.round((100 * pageCompleted) / pageExpected) : 0;
  const avgCompliance = summary ? (summary.avgCompliance ?? 0) : pageAvgCompliance;
  const windowCompliance = summary?.compliance || null;   // { pooled, mean, participants, expected, completed }
  const studyCompliance = summary?.studyCompliance || null;
  const weekScreenshots = summary
    ? summary.weeklyScreenshots
    : realParticipants.reduce((sum, p) => sum + (p.weeklyScreenshots || 0), 0);

  const { startDate: displayStart, endDate: displayEnd } = getWeekDateRange(weekOffset);

  return (
    <div className="overall-screen">
      {/* Header */}
      <div className="mb-6">
        <h1 className="text-3xl font-bold text-gray-800 mb-2">Participant Overview</h1>
        <p className="text-gray-600">Daily monitoring status for all enrolled participants</p>

        {/* Data Freshness Banner */}
        <div className={`mt-3 p-3 rounded-lg text-sm ${
          cacheInfo.fromCache
            ? 'bg-green-50 border border-green-200 text-green-800'
            : 'bg-yellow-50 border border-yellow-200 text-yellow-800'
        }`}>
          <div className="flex items-center justify-between">
            <div>
              {cacheInfo.fromCache ? (
                <>
                  <strong>Cached Data:</strong> Auto-refreshes hourly (on the hour).
                  {cacheInfo.refreshedAt && (
                    <span className="ml-2">
                      Last update: {new Date(cacheInfo.refreshedAt).toLocaleString('en-US', { timeZone: 'America/New_York', month: 'numeric', day: 'numeric', year: 'numeric', hour: 'numeric', minute: '2-digit', second: '2-digit', hour12: true })} EST
                    </span>
                  )}
                </>
              ) : (
                <>
                  <strong>Live Data:</strong> {cacheInfo.message || 'Cache not initialized - slower performance.'}
                </>
              )}
            </div>
            <div className="flex items-center space-x-2">
              <button
                onClick={fetchData}
                disabled={loading || refreshingCache}
                className={`px-3 py-1 text-white rounded disabled:opacity-50 text-xs ${
                  cacheInfo.fromCache ? 'bg-green-600 hover:bg-green-700' : 'bg-yellow-600 hover:bg-yellow-700'
                }`}
              >
                {loading ? 'Loading...' : 'Reload Page'}
              </button>
              <button
                onClick={handleRefreshCache}
                disabled={loading || refreshingCache}
                className="px-3 py-1 bg-purple-600 text-white rounded hover:bg-purple-700 disabled:opacity-50 text-xs"
                title="Recompute all participant statistics (admin only)"
              >
                {refreshingCache ? 'Refreshing Cache...' : 'Refresh Cache'}
              </button>
            </div>
          </div>
          {cacheMessage && (
            <div className={`mt-2 text-sm ${cacheMessage.startsWith('Error') ? 'text-red-600' : 'text-green-600'}`}>
              {cacheMessage}
            </div>
          )}
        </div>
      </div>

      {/* Summary Stats */}
      <div className="grid grid-cols-3 gap-4 mb-6">
        <div className="bg-white rounded-lg shadow p-4">
          <div className="text-sm text-gray-500">Total Participants</div>
          <div className="text-2xl font-bold text-gray-800">{realCount ?? (pagination.total || participants.length)}</div>
          {testCount > 0 && (
            <div className="text-xs text-amber-600 mt-1">
              {testCount} test account{testCount === 1 ? '' : 's'} excluded
            </div>
          )}
        </div>
        <div className="bg-white rounded-lg shadow p-4">
          <div className="text-sm text-gray-500"
               title="Check-ins received divided by check-ins expected (3 per day) over every day of this window that falls inside a participant's study period: from their start date through day 90, not after today. Quiet days count; days before the start do not. Participants with no expected check-ins this window are left out. 'mean' is the average of the per-participant rates.">
            Check-in Compliance, this window
            {testCount > 0 && <span className="text-xs text-gray-400"> (real participants only)</span>}
          </div>
          <div className="text-2xl font-bold" style={{ color: avgCompliance >= 80 ? COLORS.green : avgCompliance >= 50 ? COLORS.orange : COLORS.red }}>
            {avgCompliance}%
          </div>
          {windowCompliance && (
            <div className="text-xs text-gray-500 mt-1">
              {windowCompliance.completed} of {windowCompliance.expected} expected · mean {windowCompliance.mean ?? '—'}% · {windowCompliance.participants} in study period
            </div>
          )}
          {studyCompliance && studyCompliance.pooled !== null && studyCompliance.pooled !== undefined && (
            <div className="text-xs text-gray-600 mt-1" title="Same rule, from each participant's start date through today (or day 90).">
              Since study start: <span className="font-semibold">{studyCompliance.pooled}%</span> · mean {studyCompliance.mean ?? '—'}% · {studyCompliance.participants} participants
            </div>
          )}
        </div>
        <div className="bg-white rounded-lg shadow p-4">
          <div className="text-sm text-gray-500">Week Screenshots</div>
          <div className="text-2xl font-bold text-gray-800">
            {weekScreenshots.toLocaleString()}
          </div>
          {summary && (
            <div className="text-xs text-gray-400 mt-1">
              {summary.participantsWithData} of {realCount ?? '?'} participants with screenshots this week
            </div>
          )}
        </div>
      </div>

      {/* Week Navigation */}
      <div className="flex items-center justify-between mb-4 bg-white rounded-lg shadow px-4 py-3">
        <button
          onClick={() => setWeekOffset(weekOffset + 1)}
          className="flex items-center px-3 py-2 text-gray-600 hover:bg-gray-100 rounded-md transition-colors"
        >
          <ChevronLeft size={20} className="mr-1" /> Previous 7 Days
        </button>
        <span className="font-medium text-gray-700">
          {displayStart} to {displayEnd}
        </span>
        <button
          onClick={() => setWeekOffset(Math.max(0, weekOffset - 1))}
          disabled={weekOffset === 0}
          className="flex items-center px-3 py-2 text-gray-600 hover:bg-gray-100 rounded-md transition-colors disabled:opacity-50 disabled:cursor-not-allowed"
        >
          Next 7 Days <ChevronRight size={20} className="ml-1" />
        </button>
      </div>

      {/* Legend and Sort Controls */}
      <div className="bg-gray-50 rounded-lg p-3 mb-4 flex flex-wrap items-center justify-between">
        <div className="flex flex-wrap gap-4 text-sm">
          <div className="flex items-center gap-2">
            <Camera size={14} color={COLORS.green} />
            <span>Screenshots (≥50 good)</span>
          </div>
          <div className="flex items-center gap-2">
            <CheckCircle size={14} color={COLORS.green} />
            <span>Check-ins complete</span>
          </div>
          <div className="flex items-center gap-2">
            <CheckCircle size={14} color={COLORS.orange} />
            <span>Partial check-ins</span>
          </div>
          <div className="flex items-center gap-2">
            <XCircle size={14} color={COLORS.red} />
            <span>No check-ins</span>
          </div>
          <div className="flex items-center gap-2">
            <AlertTriangle size={14} color={COLORS.red} fill={COLORS.red} />
            <span>Safety alert</span>
          </div>
        </div>

        {/* Sort Controls */}
        <div className="flex items-center gap-2 text-sm mt-2 sm:mt-0">
          <ArrowUpDown size={14} className="text-gray-500" />
          <span className="text-gray-600">Sort by:</span>
          <select
            value={sortBy}
            onChange={(e) => handleSortChange(e.target.value)}
            className="border rounded px-2 py-1 text-sm bg-white"
          >
            <option value="compliance">Compliance</option>
            <option value="reddit">Reddit Shots</option>
            <option value="twitter">X Shots</option>
            <option value="id">Participant ID</option>
          </select>
          <button
            onClick={() => setSortDirection(sortDirection === 'asc' ? 'desc' : 'asc')}
            className="px-2 py-1 border rounded text-xs bg-white hover:bg-gray-100"
            title={`Currently: ${sortDirection === 'asc' ? 'Ascending' : 'Descending'}`}
          >
            {sortDirection === 'asc' ? '↑ Asc' : '↓ Desc'}
          </button>
        </div>
      </div>

      {/* Loading State */}
      {loading && (
        <div className="flex items-center justify-center py-12">
          <Loader2 className="animate-spin text-blue-500 mr-3" size={32} />
          <span className="text-gray-600">Loading participant data...</span>
        </div>
      )}

      {/* Error State */}
      {error && (
        <div className="bg-red-50 border border-red-200 rounded-lg p-4 text-red-700">
          <strong>Error:</strong> {error}
        </div>
      )}

      {/* Data Table */}
      {!loading && !error && (
        <div className="bg-white rounded-lg shadow overflow-hidden">
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead className="bg-gray-50 border-b">
                <tr>
                  <th className="px-4 py-3 text-left text-sm font-semibold text-gray-600">Participant</th>
                  {dayHeaders.map((d, i) => (
                    <th key={i} className="px-2 py-3 text-center text-sm font-semibold text-gray-600">
                      <div>{d.dayOfWeek}</div>
                      <div className="text-xs text-gray-400">{d.isoDate.slice(5)}</div>
                    </th>
                  ))}
                  <th className="px-3 py-3 text-center text-sm font-semibold text-gray-600">
                    <div>Weekly</div>
                    <div className="text-xs text-gray-400">EMAs</div>
                  </th>
                  <th className="px-3 py-3 text-center text-sm font-semibold" style={{ color: '#FF4500' }}>
                    <div>Reddit</div>
                    <div className="text-xs text-gray-400">shots</div>
                  </th>
                  <th className="px-3 py-3 text-center text-sm font-semibold" style={{ color: '#1DA1F2' }}>
                    <div>X</div>
                    <div className="text-xs text-gray-400">shots</div>
                  </th>
                  <th className="px-4 py-3 text-center text-sm font-semibold text-gray-600">Compliance</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-100">
                {sortedParticipants.map((participant) => {
                  const dailyStatusMap = {};
                  (participant.dailyStatus || []).forEach(d => {
                    dailyStatusMap[d.date] = d;
                  });
                  const isInactive = participant.is_active === false;
                  const isTest = participant.is_test_participant === true;

                  return (
                    <tr key={participant.id} className={`hover:bg-gray-50 ${isTest ? 'bg-amber-50/60 border-t-2 border-amber-200' : ''} ${isInactive ? 'bg-gray-50 opacity-60' : ''}`}>
                      {/* Participant ID */}
                      <td className="px-4 py-3">
                        <div className="flex items-center">
                          <button
                            onClick={() => goToParticipantView(participant.id)}
                            className="flex items-center text-blue-600 hover:text-blue-800 hover:underline"
                          >
                            <User size={16} className="mr-2 text-gray-400" />
                            {participant.id}
                          </button>
                          {participant.app_version && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-gray-100 text-gray-600 border border-gray-300"
                              title={`App version ${participant.app_version}`}
                            >
                              v{participant.app_version}
                            </span>
                          )}
                          {!isTest && (
                            <SiTrendBadge trend={participant.si_trend} onClick={() => goToSiTrend && goToSiTrend(participant.id)} />
                          )}
                          {!participant.app_version && !isTest && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-amber-100 text-amber-800 border border-amber-300"
                              title="No app version reported — this participant may be on an old build that predates version reporting."
                            >
                              version unknown
                            </span>
                          )}
                          {isTest && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs font-semibold rounded bg-amber-500 text-white"
                              title="Test account — excluded from the participant count and average compliance."
                            >
                              TEST
                            </span>
                          )}
                          {isInactive && (
                            <span className="ml-2 px-1.5 py-0.5 text-xs rounded bg-gray-300 text-gray-600">
                              inactive
                            </span>
                          )}
                          {participant.study_phase === 'scheduled' && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-sky-100 text-sky-800 border border-sky-300"
                              title={`Scheduled start ${participant.study_start_date}. Nothing is expected from this participant until then.`}
                            >
                              starts {participant.study_start_date} ({participant.days_until_start}d)
                            </span>
                          )}
                          {participant.captureDiskPaused && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-amber-100 text-amber-800 border border-amber-300"
                              title={`Capture is paused: the study app's own cache on this phone hit its 2 GB cap${participant.captureDiskUsageMb ? ` (${participant.captureDiskUsageMb} MB)` : ''}. This is the app's cache, not the phone's storage. Usually unsent HTML page captures (see the HTML badge). App 1.0.25+ frees space automatically; older builds stay paused until updated.`}
                            >
                              ⚠ capture paused (app cache full{participant.captureDiskUsageMb ? `, ${participant.captureDiskUsageMb} MB` : ''})
                            </span>
                          )}
                          {screenshotStall(participant) && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-red-100 text-red-800 border border-red-300"
                              title={`Screenshot images are not uploading: the app is still capturing (last screenshot event ${participant.lastScreenshotAt.slice(0, 16).replace('T', ' ')}) but ${participant.screenshotsWithoutImage} screenshot records in the last 14 days have no image, and the last image that did upload was ${participant.lastScreenshotImageAt ? participant.lastScreenshotImageAt.slice(0, 10) : 'never in the last 14 days'}. The images stay on the phone and are retried.${participant.screenshotLastFailure ? ` Latest error reported by the app (${participant.screenshotLastFailure.at ? participant.screenshotLastFailure.at.slice(0, 16).replace('T', ' ') : ''}): ${participant.screenshotLastFailure.reason || 'unknown'}${participant.screenshotLastFailure.signedIn === false ? '; the phone is NOT signed in (enrollment link) — re-sending the enrollment link restores it' : ''}${participant.screenshotLastFailure.pendingEvents != null ? `; ${participant.screenshotLastFailure.pendingEvents} events waiting on the phone` : ''}.` : ' The app has not reported an error (older than 1.0.29).'}`}
                            >
                              ⚠ screenshots not uploading{participant.lastScreenshotImageAt ? ` since ${participant.lastScreenshotImageAt.slice(5, 10)}` : ''}
                            </span>
                          )}
                          {htmlStall(participant) && !screenshotStall(participant) && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-orange-100 text-orange-800 border border-orange-300"
                              title={`HTML page captures are not uploading: screenshots are current but the last HTML page upload was ${participant.lastHtmlCaptureAt ? participant.lastHtmlCaptureAt.slice(0, 10) : 'never in the last 14 days'}. Unsent HTML stays on the phone and fills the app cache.${participant.htmlLastFailure ? ` Latest error reported by the app (${participant.htmlLastFailure.at ? participant.htmlLastFailure.at.slice(0, 16).replace('T', ' ') : ''}, ${participant.htmlLastFailure.stage === 'capture' ? 'while capturing the page' : 'while uploading'}): ${participant.htmlLastFailure.reason || 'unknown'}${participant.htmlLastFailure.pendingHtml != null ? `; ${participant.htmlLastFailure.pendingHtml} pages waiting on the phone` : ''}.` : ' The app has not reported an error (older than 1.0.28, or the page-source step is returning nothing).'}`}
                            >
                              ⚠ HTML not uploading{participant.lastHtmlCaptureAt ? ` since ${participant.lastHtmlCaptureAt.slice(5, 10)}` : ''}{participant.htmlLastFailure && participant.htmlLastFailure.stage === 'capture' ? ' (capture failing)' : ''}
                            </span>
                          )}
                          {(participant.htmlDroppedForSpace > 0 || participant.htmlUnsyncable > 0) && (
                            <span
                              className="ml-2 px-1.5 py-0.5 text-xs rounded bg-gray-100 text-gray-700 border border-gray-300"
                              title={`HTML pages lost in the last 14 days: ${participant.htmlDroppedForSpace || 0} dropped by the app to keep screenshot capture running when its cache was full, ${participant.htmlUnsyncable || 0} whose file was already gone.`}
                            >
                              HTML lost: {(participant.htmlDroppedForSpace || 0) + (participant.htmlUnsyncable || 0)}
                            </span>
                          )}
                        </div>
                      </td>

                      {/* Daily Status Cells */}
                      {dayHeaders.map((dayHeader, idx) => {
                        const dayData = dailyStatusMap[dayHeader.isoDate];
                        const studyStart = participant.study_start_date;

                        // Check if day is before study start
                        if (studyStart && dayHeader.isoDate < studyStart) {
                          return (
                            <td key={idx} className="px-2 py-3 text-center text-gray-400 text-xs italic">
                              —
                            </td>
                          );
                        }

                        if (!dayData) {
                          return (
                            <td key={idx} className="px-2 py-3 text-center text-gray-300">
                              —
                            </td>
                          );
                        }

                        return (
                          <td
                            key={idx}
                            className="px-2 py-3 cursor-pointer hover:bg-blue-50 transition-colors"
                            onClick={() => goToDayView(participant.id, dayHeader.isoDate)}
                            title={`Click for details - ${dayHeader.isoDate}`}
                          >
                            <div className="flex flex-col items-center space-y-1">
                              <CheckinStatus count={dayData.checkins || 0} />
                              <ScreenshotStatus count={dayData.screenshots || 0} />
                              <CrisisIndicator crisis={dayData.crisis_indicated} />
                              <SafetyAlertIndicator count={dayData.safety_alerts || 0} />
                            </div>
                          </td>
                        );
                      })}

                      {/* Weekly EMAs */}
                      <td className="px-3 py-3 text-center">
                        <div className={`text-lg font-bold ${
                          (participant.weeklyCheckins || 0) >= 14 ? 'text-green-600' :
                          (participant.weeklyCheckins || 0) >= 7 ? 'text-orange-500' : 'text-red-500'
                        }`}>
                          {participant.weeklyCheckins || 0}
                          <span className="text-xs text-gray-400 font-normal">/21</span>
                        </div>
                      </td>

                      {/* Weekly Reddit Screenshots */}
                      <td className="px-3 py-3 text-center">
                        <span className="text-lg font-medium" style={{ color: '#FF4500' }}>
                          {participant.weeklyReddit || 0}
                        </span>
                      </td>

                      {/* Weekly Twitter/X Screenshots */}
                      <td className="px-3 py-3 text-center">
                        <span className="text-lg font-medium" style={{ color: '#1DA1F2' }}>
                          {participant.weeklyTwitter || 0}
                        </span>
                      </td>

                      {/* Overall Compliance */}
                      <td className="px-4 py-3 text-center">
                        <CompliancePill value={participant.overallCompliance || 0} />
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {sortedParticipants.length === 0 && (
            <div className="text-center py-12 text-gray-500">
              No participants found. Participants will appear here once they enroll.
            </div>
          )}

          {/* Pagination Controls */}
          {pagination.total_pages > 1 && (
            <div className="flex items-center justify-between px-4 py-3 bg-gray-50 border-t">
              <div className="text-sm text-gray-600">
                Showing {((page - 1) * pagination.page_size) + 1} - {Math.min(page * pagination.page_size, pagination.total)} of {pagination.total} participants
              </div>
              <div className="flex items-center space-x-2">
                <button
                  onClick={() => setPage(Math.max(1, page - 1))}
                  disabled={page === 1}
                  className="px-3 py-1 border rounded-md text-sm hover:bg-gray-100 disabled:opacity-50 disabled:cursor-not-allowed"
                >
                  Previous
                </button>
                <span className="text-sm text-gray-600">
                  Page {page} of {pagination.total_pages}
                </span>
                <button
                  onClick={() => setPage(Math.min(pagination.total_pages, page + 1))}
                  disabled={page === pagination.total_pages}
                  className="px-3 py-1 border rounded-md text-sm hover:bg-gray-100 disabled:opacity-50 disabled:cursor-not-allowed"
                >
                  Next
                </button>
              </div>
            </div>
          )}
        </div>
      )}
    </div>
  );
};

export default OverallScreen;
