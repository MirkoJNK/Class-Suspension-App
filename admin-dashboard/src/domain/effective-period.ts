// Calendar dates are interpreted in Philippine time, never in the browser timezone.
function phtDateStart(day: string): string { return /^\d{4}-\d{2}-\d{2}$/.test(day) ? toISO(day + 'T00:00') : ''; }
function nextPhtMidnight(day: string): string {
    const start = phtDateStart(day);
    if (!start)
        return '';
    const next = new Date(Date.parse(start) + 86400000).toISOString();
    const local = localPHT(next);
    return /^\d{4}-\d{2}-\d{2}T00:00$/.test(local) && toISO(local) === next ? next : '';
}
function fullDayRange(first: string, last: string) { return { from: phtDateStart(first), to: nextPhtMidnight(last) }; }
function wholeDayPeriod(day: string) { return fullDayRange(day, day); }
function isPhtMidnight(iso: string) { const day = localPHT(iso).slice(0, 10); return !!day && phtDateStart(day) === iso; }
function inclusiveLastDate(iso: string) {
    return isPhtMidnight(iso) ? localPHT(new Date(Date.parse(iso) - 86400000).toISOString()).slice(0, 10) : '';
}
function fullCalendarPeriod(n: Notice) {
    const { from, to } = statusInterval(n);
    return n.type === 'Class suspension' && isPhtMidnight(from) && isPhtMidnight(to) && Date.parse(to) > Date.parse(from);
}
