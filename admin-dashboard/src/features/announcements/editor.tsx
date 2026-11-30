// Contract helper: not an authenticated export endpoint. The future server must validate issuer and scope.
const NOTICE_WIRE_IDS: Record<NoticeType, string> = {
    'Class suspension': 'class_suspension',
    'Partial class suspension': 'partial_suspension',
    'Resumption': 'resumption',
    'Emergency': 'emergency',
    'Weather advisory': 'weather_advisory',
    'General notice': 'general_notice'
};
const LEVEL_WIRE_IDS: Record<string, string> = {
    'Pre-school': 'preschool',
    'Elementary': 'elementary',
    'Junior High': 'jhs',
    'Senior High': 'shs',
    'College': 'college',
    'Graduate': 'graduate'
};
function NoticePeriodDetails({ n, reviewing = false }: {
    n: Notice;
    reviewing?: boolean;
}) {
    if (FIREBASE_ADMIN_ENABLED && n.type === 'General notice')
        return <>
            <dt>Reason</dt><dd>{n.reason === 'Other' ? n.otherReason : n.reason}</dd>
            <dt>Delivery mode</dt><dd>{FIREBASE_DELIVERY_MODES[n.mode]}</dd>
            <dt>Effective from</dt><dd>{displayDateTime(n.effectiveFrom)}</dd>
            <dt>Effective until</dt><dd>{displayDateTime(n.effectiveUntil)}</dd>
        </>;
    if (!isClassNotice(n))
        return null;
    const period = statusInterval(n);
    return <>
        {(n.type === 'Class suspension' || n.type === 'Resumption' && !neutralResumption(n) && !reviewing) && <><dt>Class arrangement</dt><dd>{arrangementLabel(n)}</dd></>}
        {timelessResumption(n) ? <>
            <dt>{reviewing ? 'Resumption' : 'Publication'}</dt>
            <dd>
                {reviewing ? 'Resumes on publication' : n.publishedAt ? displayDateTime(n.statusEventAt || n.publishedAt) : n.publishAt ? 'Scheduled for ' + displayDateTime(n.publishAt) : 'Not published'}
            </dd>
        </> : fullCalendarPeriod(n) ? (period.to === wholeDayPeriod(localPHT(period.from).slice(0, 10)).to ? <><dt>Effective date</dt><dd>{displayDate(period.from)}</dd></> : <>
            <dt>Effective from</dt>
            <dd>{displayDate(period.from)}</dd>
            <dt>Effective until</dt>
            <dd>{displayDate(phtDateStart(inclusiveLastDate(period.to)))}</dd>
        </>) : <>
            <dt>Effective from</dt>
            <dd>{displayDateTime(period.from)}</dd>
            <dt>Effective until</dt>
            <dd>{displayDateTime(period.to)}</dd>
        </>}
    </>;
}
function Editor() {
    const n = ui.editor;
    const errs = ui.validation;
    const classChange = isClassNotice(n);
    const allowed = new Set(n.campusIds.flatMap(cid => db.campuses.find(c => c.id === cid)?.levels || []));
    const currentPeriod = statusInterval(n);
    return <>
  <PageHead title={ui.editingId ? 'Edit announcement' : 'New announcement'}>
            <Btn kind="secondary" onClick={() => go('announcements')}>Back to announcements</Btn>
        </PageHead>
  <div className="editor-grid">
   <section className="panel padded">
                <h2 className="panel-title">Announcement details</h2>
    <div className="form-group">
                    <label htmlFor="notice-type" className="form-label">Type *</label>
                    <select id="notice-type" className="select-field" value={n.type} onChange={(e: any) => changeNoticeType(e.target.value as NoticeType)}>
                        {NOTICE_TYPES.map(t => <option key={t}>{t}</option>)}
                    </select>
                    {errs.type && <div className="form-error" role="alert">{errs.type}</div>}
                </div>
    <AppField label="Title" value={n.title} onChange={x => editField('title', x)} placeholder="e.g. Classes suspended today" error={errs.title} required/>
    {(FIREBASE_ADMIN_ENABLED && n.type === 'General notice' || n.type !== 'General notice' && n.type !== 'Resumption') && <>
      <div className="form-group">
                        <label className="form-label" htmlFor="reason">Reason *</label>
                        <select className="select-field" id="reason" value={n.reason} onChange={(e: any) => editField('reason', e.target.value)}>
                            {FIREBASE_ADMIN_ENABLED && n.type === 'General notice' && <option value="">Choose a reason</option>}
                            {(FIREBASE_ADMIN_ENABLED && n.type === 'General notice' ? FIREBASE_NOTICE_REASONS : visibleReasons(n)).map(x => <option key={x}>{x}</option>)}
                        </select>
                        {errs.reason && <div className="form-error" role="alert">{errs.reason}</div>}
                    </div>
      {n.reason === 'Other' && <AppField label="Other reason" value={n.otherReason} onChange={x => editField('otherReason', x)} error={errs.reason} placeholder="Reason for this notice"/>}
    </>}
    <div className="form-group">
                    <label className="form-label" htmlFor="details">Details *</label>
                    <textarea id="details" className={'field textarea ' + (errs.details ? 'invalid' : '')} rows={5} value={n.details} onChange={(e: any) => editField('details', e.target.value)} placeholder="Write the official message students should read" aria-invalid={!!errs.details}/>
                    <div className="helper-row">
                        <span className="form-error" role={errs.details ? 'alert' : undefined}>
                            {errs.details || ''}
                        </span>
                        <span className="form-hint">{n.details.length}/2,000</span>
                    </div>
                </div>
    {n.type === 'Class suspension' && <>
      <div className="form-group">
                        <label className="form-label" htmlFor="time-window">Time window</label>
                        <select id="time-window" className="select-field" value={n.window === 'Whole day' ? 'Whole day' : 'Custom'} onChange={(e: any) => changeFullWindow(e.target.value)}>
                            <option value="Whole day">Whole day</option>
                            <option value="Custom">Custom time period</option>
                        </select>
                    </div>
      {n.window === 'Whole day' ? <AppField label="Effective date" kind="date" value={localPHT(currentPeriod.from).slice(0, 10)} onChange={changeWholeDay} error={errs.effective} required/> : <div className="range-row">
                        <AppField label="Effective from" kind="date" value={localPHT(currentPeriod.from).slice(0, 10)} onChange={x => changeFullDate('from', x)} error={errs.effective} required/>
                        <AppField label="Effective until" kind="date" value={inclusiveLastDate(currentPeriod.to)} onChange={x => changeFullDate('to', x)} required/>
                    </div>}
      {!!currentPeriod.from && !!currentPeriod.to && (!isPhtMidnight(currentPeriod.from) || !isPhtMidnight(currentPeriod.to) || (n.window === 'Whole day' && currentPeriod.to !== wholeDayPeriod(localPHT(currentPeriod.from).slice(0, 10)).to)) && <div className="warning-box">Legacy recorded period: {displayDateTime(currentPeriod.from)} – {displayDateTime(currentPeriod.to)}. Choose complete calendar days or select Partial class suspension if appropriate. <Btn kind="secondary" onClick={() => changeWholeDay(localPHT(currentPeriod.from).slice(0, 10) || manilaToday())}>Use whole day</Btn></div>}
    </>}
    {FIREBASE_ADMIN_ENABLED && n.type === 'General notice' && <div className="range-row">
        <AppField label="Effective from (PHT)" kind="datetime-local" updateOnInput value={localPHT(n.effectiveFrom)} onChange={x => {
            delete ui.validation.effective;
            editField('effectiveFrom', toISO(x));
        }} error={errs.effective} required/>
        <AppField label="Effective until (PHT)" kind="datetime-local" updateOnInput value={localPHT(n.effectiveUntil)} onChange={x => {
            delete ui.validation.effective;
            editField('effectiveUntil', toISO(x));
        }} required/>
    </div>}
    {isPartial(n) && <>
                    <div className="range-row">
                        <AppField label="Effective from" kind="datetime-local" value={localPHT(currentPeriod.from)} onChange={x => changeEffective('effectiveFrom', x)} error={errs.effective} required/>
                        <AppField label="Effective until" kind="datetime-local" value={localPHT(currentPeriod.to)} onChange={x => changeEffective('effectiveUntil', x)} required/>
                    </div>
                </>}
    {n.type === 'Resumption' && !timelessResumption(n) && <div className="warning-box">This legacy resumption has a recorded effective period. Converting it will resume classes on publication instead.<Btn kind="secondary" onClick={() => changeNoticeType('Resumption')}>Convert to publication-time resumption</Btn>{errs.effective && <div role="alert">{errs.effective}</div>}</div>}
    {timelessResumption(n) && (errs.effective || errs.arrangement) && <div className="form-error" role="alert">{errs.effective || errs.arrangement}</div>}
    <div className="form-group">
                    <FormCheckbox checked={!!n.publishAt} label="Schedule publication" disabled={ui.editingLifecycle === 'published' || ui.editingLifecycle === 'scheduled'} onChange={checked => editField('publishAt', checked ? phtAt(1, 8) : '')}/>
                    {n.publishAt && <div className="subtle-top-gap">
                        <p className="form-hint">{FIREBASE_ADMIN_ENABLED ? 'Scheduled announcements publish while the local backend is running.' : 'Local schedule only. Automatic publication requires the backend.'}</p>
                        <AppField label="Publish on" kind="datetime-local" value={localPHT(n.publishAt)} onChange={x => editField('publishAt', toISO(x))} error={errs.publishAt}/>
                    </div>}
                </div>
   </section>
   <section className="panel padded scope-panel">
                <h2 className="panel-title">Who it applies to</h2>
    {db.organization.type === 'school' ? <>
                    <div className="scope-subheading">Campuses</div>
                    <div className="choice-grid">
                        {db.campuses.filter(c => c.active).map(c => <FormCheckbox key={c.id} checked={n.campusIds.includes(c.id)} label={c.name} onChange={() => toggleSelection('campusIds', c.id)}/>)}
                    </div>
                    {errs.campuses && <div className="form-error" role="alert">{errs.campuses}</div>}
                </> : <div className="jurisdiction-context">
                    <span className="form-label">City</span>
                    <strong>
                        {JURISDICTIONS.find(j => j.id === db.organization.jurisdictionId)?.name || 'Not assigned'}
                    </strong>
                    {errs.jurisdiction && <div className="form-error" role="alert">{errs.jurisdiction}</div>}
                </div>}
    {db.organization.type === 'lgu' && classChange && <>
                    <div className="scope-subheading">School type</div>
                    <div className="choice-grid">
                        {(['public', 'private'] as SchoolSector[]).map(sector => <FormCheckbox key={sector} label={sector === 'public' ? 'Public' : 'Private'} checked={!!n.schoolSectors?.includes(sector)} onChange={checked => {
                    editField('schoolSectors', checked ? [...(n.schoolSectors || []), sector] : n.schoolSectors?.filter(x => x !== sector) || []);
                }}/>)}
                    </div>
                    {errs.schoolSectors && <div className="form-error" role="alert">{errs.schoolSectors}</div>}
                </>}
    <div className="scope-subheading">Education levels</div>
                <div className="choice-grid">
                    {LEVELS.map(level => <FormCheckbox key={level} checked={n.levels.includes(level)} label={level} disabled={db.organization.type === 'school' && n.campusIds.length > 0 && !allowed.has(level)} onChange={() => toggleSelection('levels', level)}/>)}
                </div>
                {errs.levels && <div className="form-error" role="alert">{errs.levels}</div>}
    {FIREBASE_ADMIN_ENABLED && n.type === 'General notice' && <div className="form-group">
        <label htmlFor="delivery-mode" className="form-label">Delivery mode *</label>
        <select id="delivery-mode" className="select-field" value={n.mode} onChange={(e: any) => editField('mode', e.target.value)}>
            {Object.entries(FIREBASE_DELIVERY_MODES).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
        </select>
        {errs.mode && <div className="form-error" role="alert">{errs.mode}</div>}
    </div>}
    {n.type === 'Class suspension' && <>
                    <div className="scope-subheading" id="arrangement-label">Class arrangement</div>
                    <div className="radio-stack" role="radiogroup" aria-labelledby="arrangement-label">
                        {arrangementOptions(n.type).map(choice => <label className="choice" key={choice.value}>
                            <input type="radio" name="class-arrangement" value={choice.value} checked={n.arrangement === choice.value} onChange={() => editField('arrangement', choice.value)}/>
                            <span>{choice.label}</span>
                        </label>)}
                    </div>
                    {errs.arrangement && <div className="form-error" role="alert">{errs.arrangement}</div>}
                </>}
    {!FIREBASE_ADMIN_ENABLED && <div className="recipient-box">
                    <div className="stat-label">Followers who may be notified</div>
                    <div className="value">
                        {db.organization.type === 'lgu' ? '—' : n.campusIds.length && n.levels.length ? safeNumber(recipients(n)) : '—'}
                    </div>
                </div>}
    {db.organization.type === 'school' && isClassNotice(n) && n.campusIds.length > 0 && n.levels.length > 0 && policyDecisionFor(n).outcome !== 'ALLOW' && <div className="warning-box" role="status">{policyDecisionFor(n).message}</div>}
    {errs.policy && <div className="form-error" role="alert">{errs.policy}</div>}
    <div className="editor-actions">
                    {(!ui.editingId || ui.editingLifecycle === 'draft') && <Btn kind="secondary" onClick={saveDraft}>Save draft</Btn>}
                    <Btn onClick={previewReview}>{n.publishAt ? 'Review schedule' : 'Review announcement'}</Btn>
                </div>
   </section>
  </div>
 </>;
}
