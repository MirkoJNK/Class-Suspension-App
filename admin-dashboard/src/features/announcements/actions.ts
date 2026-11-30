type NoticeAction = 'View' | 'Edit' | 'Duplicate' | 'Cancel';
const actionMatrix: Record<DisplayStatus, readonly NoticeAction[]> = {
    Active: ['View', 'Edit', 'Cancel'],
    Scheduled: ['View', 'Edit', 'Cancel'],
    Draft: ['View', 'Edit'],
    Past: ['View', 'Duplicate'],
    Cancelled: ['View']
};
function authorizedNoticeWriter(): boolean {
    if (FIREBASE_ADMIN_ENABLED)
        return session?.devOnly === false && session.orgId === db.organization.id;
    if (!DEV_ENABLED || !session || session.orgId !== db.organization.id || session.role === 'system_admin')
        return false;
    const stored = loadSession();
    if (!stored || stored.uid !== session.uid || stored.orgId !== session.orgId || stored.role !== session.role)
        return false;
    const fresh = loadPlatform();
    const valid = (p: PlatformData) => p.organizations.some(o => o.id === session!.orgId && o.status === 'verified' && o.verified && o.accountStatus !== 'suspended') && p.access.some(m => m.id === session!.uid && m.orgId === session!.orgId && m.status === 'Active' && m.role === session!.role);
    return valid(platform) && valid(fresh) && (db.organization.type === 'lgu' ? session.role === 'lgu_admin' : ['organization_owner', 'organization_admin'].includes(session.role));
}
function allowedActions(n: Notice, at = Date.now()): readonly NoticeAction[] {
    return n.orgId === db.organization.id && authorizedNoticeWriter() ? actionMatrix[noticeStatus(n, at)] : ['View'];
}
function canonicalNotice(id: string): Notice | undefined {
    const local = db.announcements.find(x => x.id === id && x.orgId === db.organization.id);
    if (!local || FIREBASE_ADMIN_ENABLED)
        return local;
    try {
        if (localStorage.getItem(ORG_KEY_PREFIX + db.organization.id) || db.organization.id === 'usc-preview' && localStorage.getItem(APP_KEY)) {
            const fresh = loadWorkspaceStore(db.organization.id).announcements.find(x => x.id === id);
            if (!fresh || fresh.version !== local.version || fresh.lifecycle !== local.lifecycle || noticeStatus(fresh) !== noticeStatus(local))
                return undefined;
        }
    }
    catch {
        return undefined;
    }
    return local;
}
function workspaceCurrent(): boolean {
    if (FIREBASE_ADMIN_ENABLED)
        return true;
    try {
        if (!localStorage.getItem(ORG_KEY_PREFIX + db.organization.id) && !(db.organization.id === 'usc-preview' && localStorage.getItem(APP_KEY)))
            return true;
        const fresh = loadWorkspaceStore(db.organization.id);
        const versions = (ns: Notice[]) => JSON.stringify(ns.map(n => [n.id, n.version, n.lifecycle]).sort((a, b) => String(a[0]).localeCompare(String(b[0]))));
        return versions(fresh.announcements) === versions(db.announcements) && JSON.stringify(fresh.campuses) === JSON.stringify(db.campuses) && JSON.stringify(fresh.members) === JSON.stringify(db.members) && JSON.stringify(fresh.events) === JSON.stringify(db.events);
    }
    catch {
        return false;
    }
}
function writeAllowed(action: 'Edit' | 'Duplicate' | 'Cancel', id: string): Notice | undefined {
    if (!authorizedNoticeWriter())
        return undefined;
    const current = canonicalNotice(id);
    return current && allowedActions(current).includes(action) ? current : undefined;
}
function editorWriteAllowed(draft = false): boolean {
    if (!authorizedNoticeWriter())
        return false;
    if (!workspaceCurrent())
        return false;
    if (ui.editingOrg && ui.editingOrg !== db.organization.id)
        return false;
    if (!ui.editingId)
        return !ui.editor.id;
    const n = writeAllowed('Edit', ui.editingId);
    return !!n && ui.editor.id === n.id && ui.editingVersion === n.version && ui.editingLifecycle === n.lifecycle && (!draft || n.lifecycle === 'draft');
}
function denyEditor() {
    ui.modal = null;
    ui.confirmBusy = false;
    toast('This announcement can no longer be changed. Your unsaved text is retained.', 'error');
}
function startEditor(n?: Notice, duplicate = false) {
    if (!authorizedNoticeWriter())
        return;
    if (n) {
        const current = n.orgId === db.organization.id ? writeAllowed(duplicate ? 'Duplicate' : 'Edit', n.id) : undefined;
        if (!current) {
            toast('This action is no longer available.', 'error');
            return;
        }
        n = current;
    }
    ui.editor = n ? cloneNotice(n) : blankEditor();
    if (FIREBASE_ADMIN_ENABLED) {
        pendingPublication = null;
        if (n?.lifecycle === 'published') ui.editor.publishAt = '';
    }
    if (n && hasPeriod(n) && !['Whole day', 'Custom'].includes(ui.editor.window))
        ui.editor.window = 'Custom';
    if (duplicate && n) {
        ui.editor.id = '';
        ui.editor.title = n.title + ' (copy)';
        ui.editor.lifecycle = 'draft';
        ui.editor.version = 0;
        ui.editor.revisions = [];
        ui.editor.publishAt = '';
        ui.editor.publishedAt = '';
        ui.editor.statusEventAt = undefined;
        ui.editor.createdAt = new Date().toISOString();
        ui.editor.updatedAt = '';
    }
    ui.legacyResumeConversion = !!n && n.type === 'Resumption' && !neutralResumption(n);
    ui.editingId = !duplicate && n ? n.id : '';
    ui.editingVersion = !duplicate && n ? n.version : 0;
    ui.editingLifecycle = !duplicate && n ? n.lifecycle : '';
    ui.editingOrg = db.organization.id;
    if (ui.editor.type === 'Resumption') {
        ui.editor = {
            ...ui.editor,
            modelVersion: 4,
            neutralResumption: true,
            arrangement: undefined,
            mode: 'All',
            window: '',
            effectiveFrom: '',
            effectiveUntil: '',
            classEffectiveFrom: '',
            classEffectiveUntil: ''
        };
    }
    ui.editorDirty = false;
    ui.validation = {};
    go('new-announcement', true);
}
function editField<K extends keyof Notice>(name: K, value: Notice[K]) {
    ui.editor = { ...ui.editor, [name]: value };
    if (name === 'reason' && value !== 'Other')
        ui.editor.otherReason = '';
    ui.editorDirty = true;
    delete ui.validation[name as string];
    update();
}
function changeNoticeType(type: NoticeType) {
    const n = ui.editor;
    const arrangement = type === 'Class suspension' ? (n.arrangement === 'online_synchronous' || n.arrangement === 'online_asynchronous' ? n.arrangement : 'online_asynchronous') :
        undefined;
    const day = localPHT(statusInterval(n).from).slice(0, 10) || manilaToday();
    const period = type === 'Class suspension' ? wholeDayPeriod(day) : type === 'Partial class suspension' ? {
        from: statusInterval(n).from || wholeDayPeriod(day).from,
        to: isPartial(n) ? statusInterval(n).to : ''
    } : { from: '', to: '' };
    const reason = reasonOptionsForType(type).includes(n.reason) ? n.reason : reasonOptionsForType(type)[0] || '';
    ui.editor = {
        ...n,
        type,
        modelVersion: 4,
        neutralResumption: type === 'Resumption' ? true : undefined,
        arrangement,
        mode: FIREBASE_ADMIN_ENABLED && type === 'General notice' ? 'both' : 'All',
        window: type === 'Class suspension' ? 'Whole day' : type === 'Partial class suspension' ? 'Custom' : '',
        effectiveFrom: period.from,
        effectiveUntil: period.to,
        classEffectiveFrom: period.from,
        classEffectiveUntil: period.to,
        reason,
        otherReason: reason === 'Other' ? n.otherReason : '',
        legacyInfoWindow: false
    };
    ui.editorDirty = true;
    ui.validation = {};
    update();
}
function changeEffective(field: 'effectiveFrom' | 'effectiveUntil', value: string) {
    if (!isPartial(ui.editor))
        return;
    const iso = toISO(value);
    ui.editor = {
        ...ui.editor,
        [field]: iso,
        [field === 'effectiveFrom' ? 'classEffectiveFrom' : 'classEffectiveUntil']: iso,
        window: 'Custom'
    };
    ui.editorDirty = true;
    delete ui.validation.effective;
    update();
}
function setFullDayEditorPeriod(window: 'Whole day' | 'Custom', period: {
    from: string;
    to: string;
}) {
    if (ui.editor.type !== 'Class suspension')
        return;
    ui.editor = {
        ...ui.editor,
        window,
        modelVersion: 4,
        effectiveFrom: period.from,
        effectiveUntil: period.to,
        classEffectiveFrom: period.from,
        classEffectiveUntil: period.to
    };
    ui.editorDirty = true;
    delete ui.validation.effective;
    if (period.from && period.to && Date.parse(period.to) <= Date.parse(period.from))
        ui.validation.effective = 'End date must be on or after start date.';
    update();
}
function changeWholeDay(day: string) { setFullDayEditorPeriod('Whole day', wholeDayPeriod(day)); }
function changeFullWindow(window: string) {
    if (ui.editor.type !== 'Class suspension' || !['Whole day', 'Custom'].includes(window))
        return;
    const day = localPHT(statusInterval(ui.editor).from).slice(0, 10) || manilaToday();
    // Explicit window change initializes a same-day range, without carrying an incompatible interval.
    setFullDayEditorPeriod(window as 'Whole day' | 'Custom', wholeDayPeriod(day));
}
function changeFullDate(field: 'from' | 'to', day: string) {
    if (ui.editor.type !== 'Class suspension' || ui.editor.window !== 'Custom')
        return;
    const current = statusInterval(ui.editor);
    setFullDayEditorPeriod('Custom', field === 'from' ? { from: phtDateStart(day), to: current.to } : { from: current.from, to: nextPhtMidnight(day) });
}
function toggleSelection(field: 'campusIds' | 'levels', id: string) {
    const values = ui.editor[field];
    const selected = values.includes(id) ? values.filter(x => x !== id) : [...values, id];
    editField(field, selected);
    if (field === 'campusIds') {
        const allowed = new Set(selected.flatMap(cid => db.campuses.find(c => c.id === cid)?.levels || []));
        ui.editor.levels = ui.editor.levels.filter(x => allowed.has(x));
        update();
    }
}
function saveDraft() {
    if (FIREBASE_ADMIN_ENABLED && ui.confirmBusy)
        return;
    if (!editorWriteAllowed(true)) {
        denyEditor();
        return;
    }
    // Drafts may be incomplete, but cannot persist a forbidden reason for this notice type.
    if (ui.editor.reason && reasonOptionsForType(ui.editor.type).length &&
        !reasonOptionsForType(ui.editor.type).includes(ui.editor.reason) && !legacyReasonAllowed(ui.editor)) {
        ui.validation.reason = 'Choose a valid reason for this announcement type.';
        update();
        return;
    }
    const n = cloneNotice(ui.editor);
    if (isPartial(n) && (n.arrangement != null || n.mode !== 'All')) {
        ui.validation.effective = 'Partial suspension requires its neutral class arrangement.';
        update();
        return;
    }
    if (n.type === 'Resumption' && !neutralResumption(n)) {
        ui.validation.effective = 'Convert legacy resumption before saving.';
        update();
        return;
    }
    if (n.type === 'Class suspension' && statusInterval(n).from && statusInterval(n).to && validateNewPeriod(n).effective) {
        ui.validation.effective = validateNewPeriod(n).effective;
        update();
        return;
    }
    if (FIREBASE_ADMIN_ENABLED) {
        ui.confirmBusy = true;
        void publishFirebaseNotice(n, true);
        return;
    }
    n.orgId = db.organization.id;
    n.scope = scopeForNotice(n);
    n.modelVersion = 4;
    const previous = db.announcements.find(x => x.id === ui.editingId && x.orgId === db.organization.id);
    // Never demote an already published sample announcement to a draft.
    const replacingDraft = !!previous && previous.lifecycle === 'draft';
    n.id = replacingDraft ? previous!.id : randomId('notice');
    n.createdAt = replacingDraft ? previous!.createdAt : new Date().toISOString();
    n.updatedAt = new Date().toISOString();
    if (!n.title.trim())
        n.title = 'Untitled draft';
    n.lifecycle = 'draft';
    n.publishAt = '';
    n.publishedAt = '';
    n.statusEventAt = undefined;
    n.version = replacingDraft ? (previous!.version + 1) : 1;
    n.revisions = [
        ...(replacingDraft ? previous!.revisions : []),
        {
            version: n.version,
            at: n.updatedAt,
            actor: session?.displayName || 'Maria Santos',
            summary: 'Draft saved',
            details: n.details
        }
    ];
    const before = db;
    db = {
        ...db,
        announcements: replacingDraft ? db.announcements.map(x => x.id === previous!.id ? n : x) : [n, ...db.announcements],
        events: [announcementActivity('Saved draft', n), ...db.events]
    };
    try {
        localStorage.setItem(ORG_KEY_PREFIX + db.organization.id, JSON.stringify(db));
    }
    catch {
        db = before;
        toast('Could not save draft. Try again.', 'error');
        return;
    }
    if (db.organization.id === 'usc-preview') {
        try {
            localStorage.setItem(APP_KEY, JSON.stringify(db));
        }
        catch { /* canonical workspace already committed */ }
    }
    ui.editorDirty = false;
    ui.editingId = '';
    ui.editingVersion = 0;
    ui.editingLifecycle = '';
    ui.editor = blankEditor();
    ui.tab = 'Draft';
    go('announcements', true);
    toast(previous && !replacingDraft ? 'Draft copy saved. Original notice unchanged.' : 'Draft saved.');
}
function previewReview() {
    if (!editorWriteAllowed()) {
        denyEditor();
        return;
    }
    const original = ui.editingId ? canonicalNotice(ui.editingId) : undefined;
    if (original && (original.lifecycle === 'published' && ui.editor.publishAt || original.lifecycle === 'scheduled' && !ui.editor.publishAt)) {
        ui.validation = { publishAt: 'Keep the existing publication state when editing.' };
        update();
        return;
    }
    ui.policyRecheckMessage = '';
    ui.validation = validateEditor(ui.editor);
    if (Object.keys(ui.validation).length) {
        update();
        document.querySelector('.invalid')?.scrollIntoView({ block: 'center', behavior: 'smooth' });
        return;
    }
    const decision = policyDecisionFor(ui.editor);
    ui.policyDecision = decision;
    ui.reviewFingerprint = reviewDatasetFingerprint(ui.editor);
    ui.modalOrigin = typeof document !== 'undefined' && typeof HTMLElement !== 'undefined' && document.activeElement instanceof HTMLElement ? document.activeElement : null;
    ui.modal = decision.outcome === 'ALLOW' ? { type: 'review', title: 'Review announcement' } : {
        type: 'policy',
        title: decision.outcome === 'UNRESOLVED_POLICY' ? 'Needs review' : 'Announcement conflict'
    };
    update();
}
function proposePolicyCorrection() {
    const d = ui.policyDecision;
    if (!d?.correction)
        return;
    ui.policyProposed = {
        campusIds: [...d.correction.campusIds],
        levels: [...d.correction.levels],
        schoolSectors: d.correction.schoolSectors
    };
    ui.modal = { type: 'correction', title: 'Update selection?' };
    update();
}
function applyPolicyCorrection() {
    const c = ui.policyProposed;
    if (!c)
        return;
    ui.editor = {
        ...ui.editor,
        campusIds: [...c.campusIds],
        levels: [...c.levels],
        schoolSectors: c.schoolSectors ? [...c.schoolSectors] : ui.editor.schoolSectors
    };
    ui.editorDirty = true;
    ui.policyProposed = null;
    ui.policyDecision = null;
    ui.modal = null;
    ui.validation = {};
    update();
}
function confirmReview() {
    if (ui.modal?.type !== 'review' || !hasAdminWorkspace() || session?.role === 'system_admin' || ui.confirmBusy)
        return;
    if (!editorWriteAllowed()) {
        denyEditor();
        return;
    }
    const original = ui.editingId ? canonicalNotice(ui.editingId) : undefined;
    if (original && (original.lifecycle === 'published' && ui.editor.publishAt || original.lifecycle === 'scheduled' && !ui.editor.publishAt)) {
        denyEditor();
        return;
    }
    ui.confirmBusy = true;
    const currentValidation = validateEditor(ui.editor);
    if (Object.keys(currentValidation).length) {
        ui.confirmBusy = false;
        ui.validation = currentValidation;
        ui.modal = null;
        update();
        return;
    }
    const currentDecision = policyDecisionFor(ui.editor);
    const freshFingerprint = reviewDatasetFingerprint(ui.editor);
    if (Object.keys(currentValidation).length || currentDecision.outcome !== 'ALLOW' || freshFingerprint !== ui.reviewFingerprint) {
        ui.confirmBusy = false;
        ui.validation = currentValidation;
        ui.policyDecision = currentDecision;
        ui.modal = { type: 'policy', title: 'Review updated announcement' };
        ui.policyRecheckMessage = freshFingerprint !== ui.reviewFingerprint ? 'An announcement changed. Review the updated conflict.' : '';
        update();
        return;
    }
    // Recheck the selected reason on confirmation: stale form state must not bypass the editor options.
    if (ui.editor.reason && reasonOptionsForType(ui.editor.type).length &&
        !reasonOptionsForType(ui.editor.type).includes(ui.editor.reason) && !legacyReasonAllowed(ui.editor)) {
        ui.confirmBusy = false;
        ui.validation.reason = 'Choose a valid reason for this announcement type.';
        ui.modal = null;
        update();
        return;
    }
    if (FIREBASE_ADMIN_ENABLED) {
        void publishFirebaseNotice(ui.editor);
        return;
    }
    const n = cloneNotice(ui.editor);
    n.orgId = db.organization.id;
    n.scope = scopeForNotice(n);
    n.modelVersion = 4;
    const previous = db.announcements.find(x => x.id === ui.editingId && x.orgId === db.organization.id);
    const now = new Date().toISOString();
    n.legacyInfoWindow = !!(previous && isInformational(n) && (!previous.modelVersion || previous.legacyInfoWindow) && previous.type === n.type && n.effectiveUntil);
    n.id = previous?.id || randomId('notice');
    n.createdAt = previous?.createdAt || now;
    n.updatedAt = now;
    n.version = (previous?.version || 0) + 1;
    n.lifecycle = n.publishAt ? 'scheduled' : 'published';
    n.publishedAt = n.publishAt ? '' : (previous?.lifecycle === 'published' && previous.publishedAt ? previous.publishedAt : now);
    n.statusEventAt = timelessResumption(n) && !n.publishAt ? now : undefined;
    n.revisions = [
        ...(previous?.revisions || []),
        {
            version: n.version,
            at: now,
            actor: session?.displayName || 'Maria Santos',
            summary: n.lifecycle === 'scheduled' ? 'Scheduled' : previous ? 'Updated' : 'Posted',
            details: n.details,
            previousSnapshot: previous ? {
                type: previous.type,
                arrangement: previous.arrangement,
                mode: previous.mode,
                window: previous.window,
                effectiveFrom: previous.effectiveFrom,
                effectiveUntil: previous.effectiveUntil,
                classEffectiveFrom: previous.classEffectiveFrom,
                classEffectiveUntil: previous.classEffectiveUntil,
                scope: previous.scope,
                publishedAt: previous.publishedAt,
                statusEventAt: previous.statusEventAt,
                modelVersion: previous.modelVersion,
                neutralResumption: previous.neutralResumption
            } : undefined
        }
    ];
    const oldStore = db;
    db = {
        ...db,
        announcements: previous ? db.announcements.map(x => x.id === n.id ? n : x) : [n, ...db.announcements],
        events: [...db.events]
    };
    db.events.unshift(announcementActivity(n.lifecycle === 'scheduled' ? 'Scheduled' : previous ? 'Edited' : 'Posted', n));
    try {
        localStorage.setItem(ORG_KEY_PREFIX + db.organization.id, JSON.stringify(db));
    }
    catch {
        db = oldStore;
        ui.confirmBusy = false;
        toast('Could not save announcement. Try again.', 'error');
        return;
    }
    if (db.organization.id === 'usc-preview') {
        try {
            localStorage.setItem(APP_KEY, JSON.stringify(db));
        }
        catch { /* canonical workspace already committed */ }
    }
    ui.confirmBusy = false;
    ui.modal = null;
    ui.editorDirty = false;
    ui.editingId = '';
    ui.editingVersion = 0;
    ui.editingLifecycle = '';
    ui.editor = blankEditor();
    ui.tab = n.lifecycle === 'scheduled' ? 'Scheduled' : 'All';
    go('announcements', true);
    toast(n.lifecycle === 'scheduled' ? 'Announcement scheduled in this workspace.' : 'Announcement saved to workspace.');
}
function confirmAction(title: string, message: string, label: string, action: () => void, destructive = true, requiresSuspensionReason = false) {
    ui.modalOrigin = typeof document !== 'undefined' && typeof HTMLElement !== 'undefined' && document.activeElement instanceof HTMLElement ? document.activeElement : null;
    ui.modal = { type: 'confirm', title, message, action, actionLabel: label, destructive, requiresSuspensionReason };
    update();
}
function dismissModal() {
    if (FIREBASE_ADMIN_ENABLED && ui.confirmBusy)
        return;
    if (ui.modal?.type === 'setup-link')
        ui.schoolSetupLink = '';
    ui.pendingRoute = '';
    ui.pendingHistoryDirection = 0;
    const restoreId = ui.focusCancelId;
    const restoreElement = ui.modalOrigin;
    ui.modal = null;
    ui.dialogCampus = null;
    ui.focusCancelId = '';
    ui.modalOrigin = null;
    update();
    if (restoreId) {
        const original = document.querySelector<HTMLElement>(`[data-cancel-id="${restoreId}"]`);
        (original || document.querySelector<HTMLElement>('#dashboard-main'))?.focus();
    }
    else
        restoreElement?.focus?.({ preventScroll: true });
}
function requestCancel(n: Notice) {
    const current = n.orgId === db.organization.id ? writeAllowed('Cancel', n.id) : undefined;
    if (!current) {
        toast('This action is no longer available.', 'error');
        return;
    }
    n = current;
    const version = n.version, org = n.orgId;
    ui.modalOrigin = typeof document !== 'undefined' && typeof HTMLElement !== 'undefined' && document.activeElement instanceof HTMLElement ? document.activeElement : null;
    const scheduled = n.lifecycle === 'scheduled';
    ui.focusCancelId = n.id;
    ui.modal = {
        type: 'confirm',
        title: scheduled ? 'Cancel scheduled announcement?' : 'Cancel announcement?',
        message: `Cancel “${n.title}” for ${scopeText(n)}? ${scheduled ? 'It will not be published.' : 'It will no longer be active.'}`,
        actionLabel: 'Cancel announcement',
        safeLabel: 'Keep announcement',
        destructive: true,
        action: () => cancelAnnouncement(n.id, version, org)
    };
    update();
}
function cancelAnnouncement(id: string, version?: number, org?: string): boolean {
    const current = writeAllowed('Cancel', id);
    if (!current || !workspaceCurrent() || (version !== undefined && current.version !== version) || (org !== undefined && current.orgId !== org)) {
        dismissModal();
        toast('This announcement is no longer available to cancel.', 'error');
        return false;
    }
    if (FIREBASE_ADMIN_ENABLED) {
        void cancelFirebaseNotice(current);
        return true;
    }
    const now = new Date().toISOString();
    const copy = cloneNotice(current);
    copy.lifecycle = 'cancelled';
    copy.version += 1;
    copy.updatedAt = now;
    copy.revisions.push({
        version: copy.version,
        at: now,
        actor: session?.displayName || 'Maria Santos',
        summary: 'Cancelled',
        details: copy.details
    });
    const previous = db;
    db = {
        ...db,
        announcements: db.announcements.map(n => n.id === id ? copy : n),
        events: [announcementActivity('Cancelled', copy), ...db.events]
    };
    try {
        localStorage.setItem(ORG_KEY_PREFIX + db.organization.id, JSON.stringify(db));
    }
    catch (e) {
        db = previous;
        dismissModal();
        toast('Could not save cancellation. Try again.', 'error');
        return false;
    }
    if (db.organization.id === 'usc-preview') {
        try {
            localStorage.setItem(APP_KEY, JSON.stringify(db));
        }
        catch { /* canonical workspace already committed */ }
    }
    dismissModal();
    toast('Announcement cancelled.');
    return true;
}
