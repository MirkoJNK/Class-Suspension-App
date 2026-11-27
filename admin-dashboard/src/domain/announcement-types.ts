const LEVELS = ['Pre-school', 'Elementary', 'Junior High', 'Senior High', 'College', 'Graduate'];
// Reasons are type-specific. Earlier saved notices retain their historic values.
const INCIDENT_REASONS = ['Heavy rain', 'Flooding', 'Typhoon signal', 'Power interruption', 'Transport strike', 'Other'] as const;
const WEATHER_REASONS = ['Heavy rain', 'Flooding', 'Typhoon signal', 'Other'] as const;
function reasonOptionsForType(type: NoticeType): readonly string[] {
    return type === 'Weather advisory' ? WEATHER_REASONS :
        type === 'Emergency' || isSuspension({ type }) ? INCIDENT_REASONS : [];
}
// A removed option may still be the saved reason on an existing unconverted record.
// It is presented once on edit, never offered to newly created notices.
function legacyReasonAllowed(n: Notice): boolean {
    if (!ui.editingId || reasonOptionsForType(n.type).includes(n.reason))
        return false;
    const original = db.announcements.find(x => x.id === ui.editingId && x.orgId === db.organization.id);
    return !!original && original.type === n.type && original.reason === n.reason && !!n.reason.trim();
}
function visibleReasons(n: Notice): readonly string[] {
    const allowed = reasonOptionsForType(n.type);
    return legacyReasonAllowed(n) ? [n.reason, ...allowed] : allowed;
}
const NOTICE_TYPES = [
    'Class suspension',
    'Partial class suspension',
    'Resumption',
    'Emergency',
    'Weather advisory',
    'General notice'
] as const;
type Lifecycle = 'draft' | 'published' | 'scheduled' | 'retracted' | 'resolved' | 'cancelled';
type NoticeType = typeof NOTICE_TYPES[number];
type SuspensionArrangement = 'online_asynchronous' | 'online_synchronous' | 'full_suspension';
type ResumptionArrangement = 'face_to_face' | 'online_asynchronous' | 'online_synchronous';
type ClassArrangement = SuspensionArrangement | ResumptionArrangement;
const SUSPENSION_ARRANGEMENTS: ReadonlyArray<{
    value: SuspensionArrangement;
    label: string;
}> = [
    { value: 'online_asynchronous', label: 'Online asynchronous' },
    { value: 'online_synchronous', label: 'Online synchronous' },
    { value: 'full_suspension', label: 'Full suspension' }
];
const RESUMPTION_ARRANGEMENTS: ReadonlyArray<{
    value: ResumptionArrangement;
    label: string;
}> = [
    { value: 'face_to_face', label: 'Face-to-face' },
    { value: 'online_asynchronous', label: 'Online asynchronous' },
    { value: 'online_synchronous', label: 'Online synchronous' }
];
const isSuspension = (n: {
    type: string;
}) => n.type === 'Class suspension' || n.type === 'Partial class suspension';
const isPartial = (n: {
    type: string;
}) => n.type === 'Partial class suspension';
const isClassNotice = (n: {
    type: string;
}) => isSuspension(n) || n.type === 'Resumption';
const cancellationInstruction = (n: Notice) => isPartial(n) || n.arrangement === 'full_suspension';
const timelessResumption = (n: Notice) => n.type === 'Resumption' && n.modelVersion === 4;
const neutralResumption = (n: Notice) => timelessResumption(n) && n.neutralResumption === true && n.arrangement == null && n.mode === 'All' && !n.window && !n.effectiveFrom && !n.effectiveUntil && !n.classEffectiveFrom && !n.classEffectiveUntil;
const releasesCancellation = (n: Notice) => neutralResumption(n) || (timelessResumption(n) && n.neutralResumption !== true && n.arrangement === 'face_to_face');
const hasPeriod = (n: Notice) => isSuspension(n) || (n.type === 'Resumption' && !timelessResumption(n));
const isInformational = (n: {
    type: string;
}) => !isClassNotice(n);
function arrangementOptions(type: string) {
    return type === 'Class suspension' ? SUSPENSION_ARRANGEMENTS : type === 'Resumption' ? RESUMPTION_ARRANGEMENTS : [];
}
function arrangementLabel(n: Notice) {
    return n.arrangement ? arrangementOptions(n.type).find(x => x.value === n.arrangement)?.label || n.arrangement : 'Legacy target: ' + (n.mode || 'not specified');
}
function statusInterval(n: Notice) {
    return {
        from: n.effectiveFrom || n.classEffectiveFrom || '',
        to: n.effectiveUntil || n.classEffectiveUntil || ''
    };
}
function recordDate(n: Notice) {
    return hasPeriod(n) ? (statusInterval(n).from || n.createdAt) : (n.publishedAt || n.publishAt || n.createdAt);
}
