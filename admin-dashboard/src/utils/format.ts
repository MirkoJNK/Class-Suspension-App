function randomId(prefix: string) {
    return prefix + '_' + (globalThis.crypto && 'randomUUID' in globalThis.crypto ? globalThis.crypto.randomUUID().slice(0, 12) : Math.random().toString(36).slice(2, 14));
}
const dtf = new Intl.DateTimeFormat('en-PH', {
    timeZone: 'Asia/Manila',
    month: 'short',
    day: 'numeric',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
    hour12: true
});
const dateFmt = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', month: 'short', day: 'numeric', year: 'numeric' });
const fullDateFmt = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' });
function displayDate(iso: string) { return iso && Number.isFinite(Date.parse(iso)) ? dateFmt.format(new Date(iso)) : '—'; }
function displayDateTime(iso: string) { return iso && Number.isFinite(Date.parse(iso)) ? dtf.format(new Date(iso)) : '—'; }
function displayTime(iso: string) {
    if (!iso)
        return '—';
    return new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', hour: 'numeric', minute: '2-digit', hour12: true }).format(new Date(iso));
}
function localPHT(iso: string) {
    if (!iso || !Number.isFinite(Date.parse(iso)))
        return '';
    const parts = new Intl.DateTimeFormat('sv-SE', {
        timeZone: 'Asia/Manila',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
        hourCycle: 'h23'
    }).format(new Date(iso));
    return parts.replace(' ', 'T');
}
function toISO(local: string) {
    if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(local))
        return '';
    const d = new Date(local + ':00+08:00');
    return !Number.isFinite(d.getTime()) || localPHT(d.toISOString()) !== local ? '' : d.toISOString();
}
function manilaToday() { return localPHT(new Date().toISOString()).slice(0, 10); }
function phtAt(offsetDays: number, hour: number, minute = 0) {
    const today = manilaToday();
    const base = new Date(today + 'T00:00:00+08:00');
    const d = new Date(base.getTime() + offsetDays * 86400000 + hour * 3600000 + minute * 60000);
    return d.toISOString();
}
function safeNumber(n: number) { return new Intl.NumberFormat('en-US').format(n); }
const sortDesc = (a: string, b: string) => new Date(b).getTime() - new Date(a).getTime();
