// v1.7 campus removal. Delete in the UI means an audited archive, never loss of
// campus identifiers, old notice scopes or historical follower metadata.
type CampusDeleteBlocker = {
    message: string;
    notice?: Notice;
    external: boolean;
};
function authorizedCampusManager(): boolean {
    return hasAdminWorkspace() && db.organization.type === 'school' && session?.orgId === db.organization.id &&
        (session.role === 'organization_owner' || session.role === 'organization_admin');
}
function campusDeleteBlocker(c: Campus, at = Date.now()): CampusDeleteBlocker | null {
    if (!canonicalGeo(c.jurisdictionId || c.city) ||
        !platform.organizations.find(o => o.id === db.organization.id)?.schoolSector)
        return {
            message: 'Confirm this campus location and school type before deleting it.',
            external: false
        };
    // A still-relevant class instruction must not lose its target through deletion.
    // Unpublished scheduled publications also reserve the campus until cancelled/updated.
    const own = db.announcements.find(n => n.orgId === db.organization.id && n.campusIds.includes(c.id) && isClassNotice(n) &&
        (n.lifecycle === 'scheduled' || (n.lifecycle === 'published' && Date.parse(statusInterval(n).to) > at)));
    if (own)
        return {
            message: 'This campus is used by an active or scheduled announcement. Update that announcement first.',
            notice: own,
            external: false
        };
    // Schools cannot evade an already-effective government full suspension by
    // hiding the corresponding physical campus from their current organization.
    const lgu = applicableLGUNotices(at).find(x => !x.startsLater && cancellationInstruction(x.notice) &&
        x.matchedPairs.some(p => p.campusId === c.id));
    if (lgu)
        return {
            message: 'This campus is covered by an active LGU suspension. Review that announcement before changing the campus.',
            notice: lgu.notice,
            external: true
        };
    return null;
}
function showCampusDeleteBlocker(blocker: CampusDeleteBlocker) {
    ui.modal = {
        type: 'campus-delete-blocked',
        title: 'Cannot delete campus',
        message: blocker.message,
        noticeId: blocker.external ? undefined : blocker.notice?.id,
        externalNoticeId: blocker.external ? blocker.notice?.id : undefined
    };
    update();
}
function requestDeleteCampus(id: string) {
    if (!authorizedCampusManager()) {
        toast('You cannot delete this campus.', 'error');
        return;
    }
    const c = db.campuses.find(x => x.id === id && x.active);
    if (!c) {
        toast('This campus is no longer available.', 'error');
        return;
    }
    const blocker = FIREBASE_ADMIN_ENABLED ? null : campusDeleteBlocker(c);
    ui.modalOrigin = typeof document !== 'undefined' && typeof HTMLElement !== 'undefined' && document.activeElement instanceof HTMLElement ? document.activeElement : null;
    if (blocker) {
        showCampusDeleteBlocker(blocker);
        return;
    }
    ui.modal = {
        type: 'confirm',
        title: 'Delete campus?',
        message: `Delete “${c.name}” from your school? Past announcements will be kept.`,
        actionLabel: 'Delete campus',
        safeLabel: 'Keep campus',
        destructive: true,
        action: () => deleteCampus(id)
    };
    update();
}
function deleteCampus(id: string): boolean {
    if (!authorizedCampusManager()) {
        dismissModal();
        toast('You cannot delete this campus.', 'error');
        return false;
    }
    if (FIREBASE_ADMIN_ENABLED) {
        void changeFirebaseCampus(id, 'DELETE', {});
        return true;
    }
    // Re-read the organization store so a deletion confirmed from an old dialog
    // cannot override a changed campus or a newly published school notice.
    const current = loadWorkspaceStore(db.organization.id);
    const c = current.campuses.find(x => x.id === id && x.active);
    if (!c) {
        db = current;
        dismissModal();
        toast('This campus has already been deleted or changed.', 'error');
        return false;
    }
    const previous = db;
    db = current;
    const blocker = campusDeleteBlocker(c);
    if (blocker) {
        showCampusDeleteBlocker(blocker);
        return false;
    }
    const now = new Date().toISOString();
    const actor = session?.displayName || 'School administrator';
    const next: Store = {
        ...db,
        campuses: db.campuses.map(x => x.id === id ? { ...x, active: false, deletedAt: now, deletedBy: actor } : x),
        events: [
            {
                id: randomId('audit'),
                at: now,
                actor,
                action: 'Deleted campus',
                record: c.name,
                recordId: id
            },
            ...db.events
        ]
    };
    // Commit only after a successful local save; rollback in-memory state AND
    // the older USC compatibility key if the second write fails.
    const key = ORG_KEY_PREFIX + db.organization.id, oldKey = localStorage.getItem(key);
    const legacy = db.organization.id === 'usc-preview' ? localStorage.getItem(APP_KEY) : null;
    try {
        localStorage.setItem(key, JSON.stringify(next));
        if (db.organization.id === 'usc-preview')
            localStorage.setItem(APP_KEY, JSON.stringify(next));
    }
    catch (e) {
        try {
            if (oldKey === null)
                localStorage.removeItem(key);
            else
                localStorage.setItem(key, oldKey);
            if (db.organization.id === 'usc-preview') {
                if (legacy === null)
                    localStorage.removeItem(APP_KEY);
                else
                    localStorage.setItem(APP_KEY, legacy);
            }
        }
        catch { }
        db = previous;
        dismissModal();
        toast('Could not delete campus. Try again.', 'error');
        return false;
    }
    db = next;
    dismissModal();
    toast('Campus deleted.');
    return true;
}
function addCampus(name: string, code: string, levels: string[], id?: string) {
    if (!authorizedCampusManager() || !canonicalGeo(code))
        return;
    if (FIREBASE_ADMIN_ENABLED) {
        void changeFirebaseCampus(id, id ? 'PATCH' : 'POST', { name, jurisdictionId: code, levels });
        return;
    }
    const c = db.campuses.find(x => x.id === id);
    if (id && (!c || !c.active)) {
        toast('This campus is no longer available to edit.', 'error');
        return;
    }
    const value: Campus = {
        id: c?.id || randomId('campus'),
        name: name.trim(),
        city: locationLabel(code),
        jurisdictionId: code,
        geoMappingVersion: GEO_DIRECTORY_VERSION,
        levels,
        followers: c?.followers || 0,
        active: true
    };
    db.campuses = c ? db.campuses.map(x => x.id === id ? value : x) : [...db.campuses, value];
    audit(c ? 'Edited campus' : 'Added campus', value.name, value.id);
    persist();
    ui.dialogCampus = null;
    ui.modal = null;
    update();
    toast(c ? 'Campus updated.' : 'Campus added.');
}
