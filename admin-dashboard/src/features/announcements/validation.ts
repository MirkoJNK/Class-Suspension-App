function blankEditor(): Notice {
    return {
        id: '',
        orgId: db.organization.id,
        title: '',
        type: FIREBASE_ADMIN_ENABLED ? 'General notice' : 'Class suspension',
        reason: FIREBASE_ADMIN_ENABLED ? '' : 'Heavy rain',
        otherReason: '',
        details: '',
        campusIds: [],
        jurisdictionId: db.organization.type === 'lgu' ? db.organization.jurisdictionId : undefined,
        levels: [],
        mode: FIREBASE_ADMIN_ENABLED ? 'both' : 'All',
        arrangement: FIREBASE_ADMIN_ENABLED ? undefined : 'online_asynchronous',
        window: FIREBASE_ADMIN_ENABLED ? 'Custom' : 'Whole day',
        effectiveFrom: FIREBASE_ADMIN_ENABLED ? '' : wholeDayPeriod(manilaToday()).from,
        effectiveUntil: FIREBASE_ADMIN_ENABLED ? '' : wholeDayPeriod(manilaToday()).to,
        classEffectiveFrom: FIREBASE_ADMIN_ENABLED ? undefined : wholeDayPeriod(manilaToday()).from,
        classEffectiveUntil: FIREBASE_ADMIN_ENABLED ? undefined : wholeDayPeriod(manilaToday()).to,
        modelVersion: 4,
        schoolSectors: db.organization.type === 'lgu' ? ['public', 'private'] : undefined,
        sourceUrl: '',
        publishAt: '',
        publishedAt: '',
        createdAt: new Date().toISOString(),
        updatedAt: '',
        lifecycle: 'draft',
        version: 0,
        revisions: []
    };
}
function cloneNotice(n: Notice): Notice {
    return {
        ...n,
        campusIds: [...n.campusIds],
        levels: [...n.levels],
        scope: n.scope ? ({
            ...n.scope,
            levelIds: [...n.scope.levelIds],
            ...(n.scope.kind === 'school' ? { campusIds: [...n.scope.campusIds] } : { schoolSectors: n.scope.schoolSectors ? [...n.scope.schoolSectors] : undefined })
        } as AnnouncementScope) : undefined,
        schoolSectors: n.schoolSectors ? [...n.schoolSectors] : undefined,
        revisions: [...n.revisions]
    };
}
function validateNewPeriod(n: Notice): Validation {
    const v: Validation = {};
    const { from, to } = statusInterval(n);
    if (n.type === 'Resumption') {
        if (n.modelVersion !== 4 || from || to || n.window || n.classEffectiveFrom || n.classEffectiveUntil)
            v.effective = 'Convert this legacy resumption to publication-time resumption before saving.';
        return v;
    }
    if (!isSuspension(n))
        return v;
    const valid = (x: string) => {
        if (!x || !Number.isFinite(Date.parse(x)))
            return false;
        try {
            return new Date(x).toISOString() === x;
        }
        catch {
            return false;
        }
    };
    if (!valid(from) || !valid(to))
        v.effective = 'Set a valid effective period.';
    else if (Date.parse(to) <= Date.parse(from))
        v.effective = 'End time must be after start time.';
    else if (n.classEffectiveFrom !== undefined && n.classEffectiveFrom !== n.effectiveFrom || n.classEffectiveUntil !== undefined && n.classEffectiveUntil !== n.effectiveUntil)
        v.effective = 'Effective period fields disagree.';
    else if (n.type === 'Class suspension') {
        if (!['Whole day', 'Custom'].includes(n.window) || !fullCalendarPeriod(n) || (n.window === 'Whole day' && to !== wholeDayPeriod(localPHT(from).slice(0, 10)).to))
            v.effective = 'Choose complete calendar days, or explicitly select Partial class suspension.';
    }
    else if (n.window !== 'Custom')
        v.effective = 'Choose a custom effective range.';
    return v;
}
function validateEditor(n: Notice): Validation {
    const v: Validation = {};
    if (!NOTICE_TYPES.includes(n.type))
        v.type = 'Select a valid announcement type.';
    if (!n.title.trim())
        v.title = 'Enter an announcement title.';
    if (!n.details.trim())
        v.details = 'Enter the official message.';
    if (n.details.length > 2000)
        v.details = 'Keep the message within 2,000 characters.';
    if (FIREBASE_ADMIN_ENABLED) {
        if (n.type !== 'General notice')
            v.type = 'Choose General notice.';
        if (!FIREBASE_NOTICE_REASONS.includes(n.reason))
            v.reason = 'Choose a valid reason.';
        else if (n.reason === 'Other' && !n.otherReason.trim())
            v.reason = 'Enter a reason.';
        if (!Object.prototype.hasOwnProperty.call(FIREBASE_DELIVERY_MODES, n.mode))
            v.mode = 'Choose a delivery mode.';
        if (!Number.isFinite(Date.parse(n.effectiveFrom)) || !Number.isFinite(Date.parse(n.effectiveUntil)))
            v.effective = 'Enter the effective start and end.';
        else if (Date.parse(n.effectiveUntil) <= Date.parse(n.effectiveFrom))
            v.effective = 'End time must be after start time.';
    }
    else if (n.type !== 'General notice' && n.type !== 'Resumption') {
        if (!n.reason)
            v.reason = 'Choose a reason.';
        else if (!reasonOptionsForType(n.type).includes(n.reason) && !legacyReasonAllowed(n))
            v.reason = 'Choose a valid reason for this announcement type.';
        if (n.reason === 'Other' && !n.otherReason.trim())
            v.reason = 'Enter a reason.';
    }
    if (db.organization.type === 'school' && !n.campusIds.length)
        v.campuses = 'Choose at least one campus.';
    if (db.organization.type === 'school' && n.campusIds.some(id => !db.campuses.some(c => c.id === id && c.active)))
        v.campuses = 'A selected campus is no longer available. Choose an active campus.';
    if (db.organization.type === 'lgu' && (!n.jurisdictionId || n.jurisdictionId !== db.organization.jurisdictionId))
        v.jurisdiction = 'City scope is unavailable.';
    if (!n.levels.length)
        v.levels = 'Choose at least one education level.';
    if (isClassNotice(n)) {
        const options = arrangementOptions(n.type);
        if (isPartial(n)) {
            if (n.arrangement != null || n.mode !== 'All')
                v.effective = 'Partial suspension requires its neutral class arrangement.';
        }
        else if (n.type === 'Resumption') {
            if (!neutralResumption(n))
                v.arrangement = 'Resumption must not specify a class arrangement or effective period.';
        }
        else if (n.arrangement) {
            if (!options.some(o => o.value === n.arrangement))
                v.arrangement = 'Choose a valid class arrangement.';
        }
        else if (!ui.editingId || n.modelVersion === 4)
            v.arrangement = 'Choose a class arrangement.';
        Object.assign(v, validateNewPeriod(n));
    }
    if (n.levels.some(l => !LEVELS.includes(l)))
        v.levels = 'Choose valid education levels.';
    if (n.publishAt && (Number.isNaN(Date.parse(n.publishAt)) || Date.parse(n.publishAt) <= Date.now()))
        v.publishAt = 'Choose a future publication time.';
    const eligible = n.levels.some(level => n.campusIds.some(id => db.campuses.find(c => c.id === id)?.levels.includes(level)));
    if (db.organization.type === 'school' && n.campusIds.length && n.levels.length && (!eligible || n.levels.some(level => !n.campusIds.some(id => db.campuses.find(c => c.id === id)?.levels.includes(level)))))
        v.levels = 'These campuses do not offer the selected levels.';
    if (FIREBASE_ADMIN_ENABLED && n.levels.length &&
        n.campusIds.some(id => !db.campuses.find(c => c.id === id)?.levels.some(level => n.levels.includes(level))))
        v.campuses = 'Each selected campus must offer at least one selected level.';
    if (db.organization.type === 'lgu' && isClassNotice(n) && (!n.schoolSectors?.length || !n.schoolSectors.every(x => x === 'public' || x === 'private')))
        v.schoolSectors = 'Select Public or Private.';
    return v;
}
