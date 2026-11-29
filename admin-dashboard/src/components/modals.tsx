function ModalView() {
    const m = ui.modal;
    if (!m)
        return null;
    const close = () => dismissModal();
    const notice = m.noticeId ? db.announcements.find(x => x.id === m.noticeId && x.orgId === db.organization.id) : null;
    const event = m.eventId ? db.events.find(x => x.id === m.eventId) : null;
    if (m.type === 'campus' && !ui.dialogCampus) {
        ui.geoOpen = false;
        ui.geoQuery = '';
        ui.dialogCampus = {
            id: '',
            name: '',
            city: '',
            jurisdictionId: undefined,
            levels: [],
            followers: 0,
            active: true
        };
    }
    const c = ui.dialogCampus;
    const duplicate = c && db.campuses.some(x => x.active && x.id !== c.id && x.name.toLowerCase() === c.name.trim().toLowerCase());
    const validCampus = !!c?.name.trim() && !!canonicalGeo(c?.jurisdictionId) && !!c?.levels.length && !duplicate;
    return <div className="dialog-backdrop" onMouseDown={(e: any) => {
            if (e.target === e.currentTarget && m.type !== 'review')
                close();
        }}>
        <div className="dialog" role="dialog" aria-modal="true" aria-labelledby="dialog-title" tabIndex={-1}>
    <div className="dialog-head">
                <h2 id="dialog-title">{m.title}</h2>
                <button className="icon-btn" onClick={close} aria-label="Close dialog" disabled={FIREBASE_ADMIN_ENABLED && ui.confirmBusy}>
                    <Icon name="close" size={18}/>
                </button>
            </div>
    {m.type === 'confirm' && <>
                <p className="modal-copy">{m.message}</p>
                {m.requiresSuspensionReason && <AppField label="Suspension reason" value={ui.suspensionReason}
                    onChange={value => { ui.suspensionReason = value; update(); }} required/>}
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>{m.safeLabel || 'Cancel'}</Btn>
                    <Btn kind={m.destructive ? 'danger' : 'primary'} onClick={() => { m.action?.(); }}
                        disabled={m.requiresSuspensionReason && (!ui.suspensionReason.trim() || ui.suspensionReason.trim().length > 500)}>
                        {m.actionLabel || 'Confirm'}
                    </Btn>
                </div>
            </>}
    {m.type === 'campus-delete-blocked' && <>
                <div className="warning-box" role="alert">{m.message}</div>
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>Close</Btn>
                    {m.noticeId && <Btn onClick={() => {
                    ui.modal = { type: 'detail', title: 'Announcement details', noticeId: m.noticeId };
                    update();
                }}>View announcement</Btn>}
                    {m.externalNoticeId && <Btn onClick={() => {
                    const orgs = platform.organizations.filter(o => o.type === 'lgu');
                    const n = orgs.flatMap(o => loadWorkspaceStore(o.id).announcements).find(n => n.id === m.externalNoticeId);
                    if (n)
                        openExternalLGU(n);
                    else
                        dismissModal();
                }}>View LGU announcement</Btn>}
                </div>
            </>}
    {m.type === 'review' && <>
                <div className="dialog-summary">
                    <dt>Title</dt>
                    <dd>{ui.editor.title}</dd>
                    <dt>Type</dt>
                    <dd>{ui.editor.type}</dd>
                    <dt>Issuer</dt>
                    <dd>{db.organization.name}</dd>
                    <dt>Scope</dt>
                    <dd>{scopeText(ui.editor)}</dd>
                    {db.organization.type === 'lgu' && isClassNotice(ui.editor) && <>
                        <dt>School type</dt>
                        <dd>{ui.editor.schoolSectors?.map(x => x === 'public' ? 'Public' : 'Private').join(', ')}</dd>
                    </>}
                    <NoticePeriodDetails n={ui.editor} reviewing/>
                    {ui.legacyResumeConversion && neutralResumption(ui.editor) && <>
                        <dt>Conversion</dt>
                        <dd>The original resumption is retained; this announcement resumes on publication without a class arrangement.</dd>
                    </>}
                    <dt>Publication</dt>
                    <dd>
                        {ui.editor.publishAt ? 'Scheduled for ' + displayDateTime(ui.editor.publishAt) : 'Immediately'}
                    </dd>
                </div>
    {!FIREBASE_ADMIN_ENABLED && <div className="note-box">
                    <strong>Followers who may be notified: {db.organization.type === 'lgu' ? '—' : safeNumber(recipients(ui.editor))}</strong>
                </div>}
    {overlaps(ui.editor).length > 0 && <div className="warning-box">This overlaps {overlaps(ui.editor).length} existing suspension{overlaps(ui.editor).length > 1 ? 's' : ''} for the selected scope and time. <button className="overlap-link" onClick={() => {
                    const other = overlaps(ui.editor)[0];
                    ui.modal = { type: 'detail', title: 'Overlapping announcement', noticeId: other.id };
                    update();
                }}>Review existing notice</button></div>}
    <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close} disabled={FIREBASE_ADMIN_ENABLED && ui.confirmBusy}>Keep editing</Btn>
                    <Btn onClick={confirmReview} disabled={FIREBASE_ADMIN_ENABLED && ui.confirmBusy}>
                        {FIREBASE_ADMIN_ENABLED && ui.confirmBusy ? 'Saving…' : ui.editor.publishAt ? 'Save schedule' : 'Save announcement'}
                    </Btn>
                </div>
            </>}
    {m.type === 'provision' && <>
                <div className="dialog-summary">
                    <dt>Official organization name</dt>
                    <dd>{ui.orgExistingId ? platform.organizations.find(o => o.id === ui.orgExistingId)?.name : ui.orgName}</dd>
                    {!ui.orgExistingId && <>
                    <dt>Short name</dt>
                    <dd>{ui.orgShortName.trim()}</dd>
                    <dt>Type</dt>
                    <dd>{ui.orgType === 'lgu' ? 'LGU' : 'School / University'}</dd>
                    {ui.orgType === 'school' && <><dt>School type</dt><dd>{ui.orgSector === 'public' ? 'Public' : 'Private'}</dd></>}
                    {ui.orgType === 'lgu' && <><dt>City</dt><dd>{JURISDICTIONS.find(j => j.id === ui.orgJurisdiction)?.name}</dd></>}
                    </>}
                    <dt>Administrator</dt>
                    <dd>{ui.orgOwner}</dd>
                    <dt>Email</dt>
                    <dd>{ui.orgEmail}</dd>
                </div>
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>Keep editing</Btn>
                    <Btn onClick={commitOrganization} disabled={FIREBASE_ADMIN_ENABLED && ui.confirmBusy}>{FIREBASE_ADMIN_ENABLED ? (ui.confirmBusy ? 'Creating…' : 'Create account') : ui.orgEditId ? 'Save changes' : 'Create organization'}</Btn>
                </div>
            </>}
    {m.type === 'setup-link' && <>
                <p className="modal-copy">Share this link privately with the administrator so they can choose a password.</p>
                <input className="field" aria-label="Password setup link" value={ui.schoolSetupLink} readOnly onFocus={(e: any) => e.target.select()}/>
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>Done</Btn>
                    <Btn onClick={() => { void navigator.clipboard.writeText(ui.schoolSetupLink).then(
                        () => toast('Setup link copied.'), () => toast('Select and copy the link from the field.', 'error')); }}>Copy setup link</Btn>
                </div>
            </>}
    {m.type === 'campus' && c && <>
                <AppField label="Campus name" value={c.name} onChange={name => { ui.dialogCampus = { ...c, name }; update(); }} placeholder="e.g. Main Campus" required/>
                <GeoPicker value={c.jurisdictionId} onChange={code => { ui.dialogCampus = { ...c, jurisdictionId: code, city: locationLabel(code) }; update(); }}/>
                <div className="form-group">
                    <label className="form-label">Levels offered *</label>
                    <div className="choice-grid">
                        {LEVELS.map(x => <FormCheckbox key={x} checked={c.levels.includes(x)} label={x} onChange={() => {
                    ui.dialogCampus = { ...c, levels: c.levels.includes(x) ? c.levels.filter(y => y !== x) : [...c.levels, x] };
                    update();
                }}/>)}
                    </div>
                </div>
                {duplicate && <div className="form-error" role="alert">A campus with this name already exists.</div>}
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>Cancel</Btn>
                    <Btn disabled={!validCampus} onClick={() => {
                const old = db.campuses.find(x => x.id === c.id);
                const save = () => addCampus(c.name, c.jurisdictionId!, c.levels, c.id || undefined);
                if (old && canonicalGeo(old.jurisdictionId || old.city) !== c.jurisdictionId)
                    confirmAction('Change campus location?', `Changing the city can change which LGU suspensions apply to ${c.name}. Historical records will stay unchanged.`, 'Change location', save);
                else
                    save();
            }}>
                        {c.id ? 'Save changes' : 'Add campus'}
                    </Btn>
                </div>
            </>}
    {m.type === 'detail' && notice && <>
                <div className="dialog-summary">
                    <dt>Title</dt>
                    <dd>{notice.title}</dd>
                    <dt>Type</dt>
                    <dd>{notice.type}</dd>
                    <dt>Status</dt>
                    <dd>{detailStatus(notice)}</dd>
                    <dt>Scope</dt>
                    <dd>{scopeText(notice)}</dd>
                    {notice.scope?.kind === 'lgu' && notice.schoolSectors?.length && <>
                        <dt>School type</dt>
                        <dd>{notice.schoolSectors.map(x => x === 'public' ? 'Public' : 'Private').join(', ')}</dd>
                    </>}
                    <NoticePeriodDetails n={notice}/>
                    {!timelessResumption(notice) && (notice.publishedAt || notice.publishAt) && <>
                        <dt>Publication</dt>
                        <dd>
                            {notice.lifecycle === 'scheduled' ? 'Scheduled for ' + displayDateTime(notice.publishAt) : notice.publishedAt ? displayDateTime(notice.publishedAt) : 'Not published'}
                        </dd>
                    </>}
                    {notice.reason && <><dt>Reason</dt><dd>{notice.reason === 'Other' ? notice.otherReason : notice.reason}</dd></>}
                    {isInformational(notice) && (!notice.modelVersion || notice.legacyInfoWindow) && notice.effectiveFrom && <>
                        <dt>Original recorded period</dt>
                        <dd>{displayDateTime(notice.effectiveFrom)} – {displayDateTime(notice.effectiveUntil)}</dd>
                    </>}
                </div>
                <p className="modal-copy">{notice.details}</p>
                {safePostUrl(notice.sourceUrl) && <p style={{ marginTop: '10px' }}>
                    <a href={safePostUrl(notice.sourceUrl)} rel="noopener noreferrer" target="_blank">Original post link</a>
                </p>}
            </>}
    {m.type === 'lgu-detail' && ui.externalNotice && <>
                <div className="dialog-summary">
                    <dt>Issuer</dt>
                    <dd>{platform.organizations.find(o => o.id === ui.externalNotice!.orgId)?.name || 'LGU'}</dd>
                    <dt>Title</dt>
                    <dd>{ui.externalNotice.title}</dd>
                    <dt>Type</dt>
                    <dd>{ui.externalNotice.type}</dd>
                    <dt>Status</dt>
                    <dd>{noticeStatus(ui.externalNotice)}</dd>
                    <dt>Scope</dt>
                    <dd>{ui.externalScope || scopeText(ui.externalNotice)}</dd>
                    <dt>School type</dt>
                    <dd>
                        {ui.externalNotice.schoolSectors?.map(x => x === 'public' ? 'Public' : 'Private').join(', ') || 'Requires confirmation'}
                    </dd>
                    <NoticePeriodDetails n={ui.externalNotice}/>
                    {ui.externalNotice.publishedAt && <><dt>Publication</dt><dd>{displayDateTime(ui.externalNotice.publishedAt)}</dd></>}
                    {ui.externalNotice.reason && <>
                        <dt>Reason</dt>
                        <dd>
                            {ui.externalNotice.reason === 'Other' ? ui.externalNotice.otherReason : ui.externalNotice.reason}
                        </dd>
                    </>}
                </div>
                <p className="modal-copy">{ui.externalNotice.details}</p>
            </>}
    {m.type === 'policy' && <>
                <div className="warning-box" role="alert">
                    {ui.policyRecheckMessage || ui.policyDecision?.message || 'Review the selected scope.'}
                </div>
                {ui.policyDecision?.evidence.map((e, i) => <div className="conflict-evidence" key={e.noticeId + '_' + i}>
                    <strong>{e.issuerName}</strong>
                    <div>{e.title}</div>
                    <div>{readablePairs(e.pairs)}</div>
                    <div>{displayDateTime(e.start)} – {displayDateTime(e.end)}</div>
                    {e.issuerId === db.organization.id ? <button className="mini-btn" onClick={() => {
                        ui.modal = { type: 'detail', title: 'Existing announcement', noticeId: e.noticeId };
                        update();
                    }}>View announcement</button> : <button className="mini-btn" onClick={() => {
                        const external = policyInputFor(ui.editor).lguNotices.find(n => n.id === e.noticeId);
                        if (external)
                            openExternalLGU(external);
                    }}>View LGU announcement</button>}
                </div>)}
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>Keep editing</Btn>
                    {ui.policyDecision?.correction && !ui.policyDecision.partialTime && <Btn onClick={proposePolicyCorrection}>Remove conflicting selections</Btn>}
                </div>
            </>}
    {m.type === 'correction' && ui.policyProposed && <>
                <p className="modal-copy">Apply these selections?</p>
                <div className="dialog-summary">
                    {db.organization.type === 'school' && <>
                        <dt>Campuses</dt>
                        <dd>
                            {ui.policyProposed.campusIds.map(id => db.campuses.find(c => c.id === id)?.name || id).join(', ')}
                        </dd>
                    </>}
                    {db.organization.type === 'lgu' && <><dt>School type</dt><dd>{ui.policyProposed.schoolSectors?.join(', ')}</dd></>}
                    <dt>Levels</dt>
                    <dd>{ui.policyProposed.levels.join(', ')}</dd>
                </div>
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={() => {
                ui.policyProposed = null;
                ui.modal = { type: 'policy', title: 'Announcement conflict' };
                update();
            }}>Keep selection</Btn>
                    <Btn onClick={applyPolicyCorrection}>Apply selection</Btn>
                </div>
            </>}
    {m.type === 'audit' && event && <>
                <div className="dialog-summary">
                    <dt>Admin</dt>
                    <dd>{event.actor}</dd>
                    <dt>Action</dt>
                    <dd>{event.action}</dd>
                    <dt>Type</dt>
                    <dd>{auditType(event)}</dd>
                    <dt>Record</dt>
                    <dd>{event.record}</dd>
                    <dt>Recorded at</dt>
                    <dd>{displayDateTime(event.at)}</dd>
                </div>
                <div className="dialog-actions">
                    <Btn kind="secondary" onClick={close}>Close</Btn>
                    {db.announcements.some(x => x.id === event.recordId && x.orgId === db.organization.id) && <Btn onClick={() => {
                    ui.modal = { type: 'detail', title: 'Announcement details', noticeId: event.recordId };
                    update();
                }}>View record</Btn>}
                </div>
            </>}
  </div>
    </div>;
}
