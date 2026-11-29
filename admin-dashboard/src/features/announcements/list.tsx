function NoticeActions({ n, compact = false }: {
    n: Notice;
    compact?: boolean;
}) {
    const actions = allowedActions(n);
    const mayCancel = actions.includes('Cancel');
    return <div className="table-actions" onClick={(e: any) => e.stopPropagation()}>
    <button className="mini-btn" onClick={() => { ui.modal = { type: 'detail', title: 'Announcement details', noticeId: n.id }; update(); }}>View</button>
    {actions.includes('Edit') && <button className="mini-btn" onClick={() => startEditor(n)}>Edit</button>}
    {actions.includes('Duplicate') && <button className="mini-btn" onClick={() => startEditor(n, true)}>Duplicate</button>}
    {mayCancel && <button className="mini-btn danger" data-cancel-id={n.id} onClick={() => requestCancel(n)}>Cancel</button>}
  </div>;
}
type OverviewRow = Notice | ApplicableLGUNotice;
function isExternalRow(row: OverviewRow): row is ApplicableLGUNotice { return 'source' in row && row.source === 'applicable_lgu'; }
function overviewRowsFor(tab: string): OverviewRow[] {
    const own = filteredNotices(tab);
    if (db.organization.type !== 'school')
        return own.slice(0, 4);
    const outside = applicableLGUNotices().filter(x => tab === 'Scheduled' ? x.startsLater : !x.startsLater);
    // No silent four-row cutoff for LGU notices; school-owned rows preserve original order.
    return [...own, ...outside].sort((a, b) => {
        const n1 = isExternalRow(a) ? a.notice : a, n2 = isExternalRow(b) ? b.notice : b;
        return Date.parse(recordDate(n2)) - Date.parse(recordDate(n1)) || n1.id.localeCompare(n2.id);
    });
}
function NoticesTable({ rows, compact = false }: {
    rows: OverviewRow[];
    compact?: boolean;
}) {
    if (!rows.length)
        return <TableEmpty message="No announcements match these filters."/>;
    return <div className="table-wrap">
        <table className="data-table">
            <thead>
                <tr>
                    <th style={{ width: '36%' }}>Title and scope</th>
                    <th>Type</th>
                    <th>Date</th>
                    <th>Status</th>
                    <th>Actions</th>
                </tr>
            </thead>
            <tbody>
                {rows.map(row => {
            const external = isExternalRow(row), n = external ? row.notice : row;
            const status = noticeStatus(n);
            const open = () => external ? openExternalLGU(n) : (ui.modal = { type: 'detail', title: 'Announcement details', noticeId: n.id }, update());
            return <tr key={n.orgId + '_' + n.id} className="clickable" onClick={open} onKeyDown={(e: any) => {
                    if (e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ')) {
                        e.preventDefault();
                        open();
                    }
                }} tabIndex={external ? 0 : undefined} aria-label={external ? 'View ' + n.title + ' from ' + row.issuer.name : undefined}>
                        <td>
                            <div className="table-title">{n.title}</div>
                            <div className="table-sub">
                                {external ? row.issuer.name + ' / ' + row.scope : scopeText(n)}
                            </div>
                        </td>
                        <td className={isPartial(n) ? "partial-type" : undefined}>{n.type}</td>
                        <td className="no-wrap">
                            {isPartial(n) ? <>{displayDateTime(statusInterval(n).from)}<br />{displayDateTime(statusInterval(n).to)}</> : fullCalendarPeriod(n) && inclusiveLastDate(statusInterval(n).to) !== localPHT(statusInterval(n).from).slice(0, 10) ? <>
                                {displayDate(statusInterval(n).from)}
                                <br />
                                {displayDate(phtDateStart(inclusiveLastDate(statusInterval(n).to)))}
                            </> : displayDate(recordDate(n))}
                        </td>
                        <td><span className={'status-text ' + status.toLowerCase()}>{status}</span></td>
                        <td>
                            {external ? <div className="table-actions" onClick={(e: any) => e.stopPropagation()}>
                                <button className="mini-btn" onClick={open}>View</button>
                            </div> : <NoticeActions n={n} compact={compact}/>}
                        </td>
                    </tr>;
        })}
            </tbody>
        </table>
    </div>;
}
function NoticeTabs({ value, setValue, all = false }: {
    value: string;
    setValue: (v: string) => void;
    all?: boolean;
}) {
    const tabs = all ? ['All', 'Active', 'Scheduled', 'Draft', 'Past', 'Cancelled'] : ['Active', 'Scheduled'];
    if (!tabs.includes(value))
        value = all ? 'All' : 'Active';
    return <div className="tabs" role="tablist" aria-label="Announcement status">
        {tabs.map(x => <button role="tab" aria-selected={x === value} key={x} className={'tab ' + (x === value ? 'active' : '')} onClick={() => setValue(x)}>
            {x}
        </button>)}
    </div>;
}
function filteredNotices(tab: string, full = false) {
    const allowed = full ? ['All', 'Active', 'Scheduled', 'Draft', 'Past', 'Cancelled'] : ['Active', 'Scheduled'];
    if (!allowed.includes(tab))
        tab = full ? 'All' : 'Active';
    return db.announcements.filter(n => {
        if (tab !== 'All' && noticeStatus(n) !== tab)
            return false;
        if (full) {
            const q = ui.search.toLowerCase().trim();
            if (q && ![n.title, n.details, n.reason, n.type, scopeText(n)].some(x => x.toLowerCase().includes(q)))
                return false;
            if (ui.typeFilter !== 'All types' && n.type !== ui.typeFilter)
                return false;
            const d = localPHT(recordDate(n)).slice(0, 10);
            const today = manilaToday();
            if (ui.dateFilter === 'This month' && d.slice(0, 7) !== today.slice(0, 7))
                return false;
            if (ui.dateFilter === 'Today' && d !== today)
                return false;
            if (ui.dateFilter === 'Next 7 days') {
                const days = (Date.parse(recordDate(n)) - Date.now()) / 86400000;
                if (days < 0 || days > 7)
                    return false;
            }
        }
        return true;
    }).sort((a, b) => sortDesc(a.updatedAt, b.updatedAt));
}
function Overview() {
    const active = db.announcements.filter(activeNotices);
    const emergency = active.find(n => n.type === 'Emergency');
    const rows = overviewRowsFor(ui.overviewTab);
    const recent = [...db.events].sort((a, b) => sortDesc(a.at, b.at)).slice(0, 3);
    return <>
  <PageHead title="Overview" date>
            {permittedRoutes().includes('new-announcement') && <Btn onClick={() => startEditor()} icon="plus">New announcement</Btn>}
        </PageHead>
  <section className="panel stats" aria-label="Overview metrics">
            <div className="stat">
                <div className="stat-label">Active announcements</div>
                <div className="stat-value">{safeNumber(active.length)}</div>
            </div>
            <div className="stat">
                <div className="stat-label">Followers</div>
                <div className="stat-value">
                    {FIREBASE_ADMIN_ENABLED || db.organization.type === 'lgu' ? '—' : safeNumber(db.campuses.filter(c => c.active).reduce((s, c) => s + c.followers, 0))}
                </div>
            </div>
        </section>
  {emergency && <div className="emergency-strip">
            <Icon name="alert" size={23}/>
            <div>
                <strong>{emergency.title}</strong>
                <small>{scopeText(emergency)} / {emergency.reason}</small>
            </div>
            <button className="strip-link" onClick={() => {
                ui.modal = { type: 'detail', title: 'Emergency details', noticeId: emergency.id };
                update();
            }}>Review emergency <Icon name="chevron" size={14}/></button>
        </div>}
  <div className="section-head">
            <h2>Announcements</h2>
            <button className="section-link" onClick={() => { ui.tab = ui.overviewTab === 'Scheduled' ? 'Scheduled' : 'Active'; go('announcements'); }}>View all <Icon name="chevron" size={13}/></button>
        </div>
  <div className="panel">
            <NoticeTabs value={ui.overviewTab} setValue={(v) => { ui.overviewTab = v; update(); }}/>
            <NoticesTable rows={rows} compact/>
        </div>
  <div className="section-head">
            <h2>Recent activity</h2>
            <button className="section-link" onClick={() => go('audit-log')}>View audit log <Icon name="chevron" size={13}/></button>
        </div>
  <div className="panel activity-list">
            {recent.map(a => <div className="activity-row" key={a.id}>
                <div className="activity-symbol"><Icon name="file" size={17}/></div>
                <div>
                    <div className="activity-main">{a.actor} {a.action.toLowerCase()}</div>
                    <div className="activity-detail">{a.record}</div>
                </div>
                <span className="activity-time">{displayTime(a.at)}</span>
            </div>)}
        </div>
    </>;
}
function Announcements() {
    const rows = filteredNotices(ui.tab, true);
    return <>
        <PageHead title="Announcements">
            {permittedRoutes().includes('new-announcement') && <Btn onClick={() => startEditor()} icon="plus">New announcement</Btn>}
        </PageHead>
        <div className="filters">
            <div className="grow">
                <input className="field" type="search" aria-label="Search announcements" placeholder="Search by title or keyword" value={ui.search} onChange={(e: any) => { ui.search = e.target.value; update(); }}/>
            </div>
            <select className="select-field" aria-label="Filter by type" value={ui.typeFilter} onChange={(e: any) => { ui.typeFilter = e.target.value; update(); }}>
                {['All types', ...NOTICE_TYPES].map(t => <option key={t}>{t}</option>)}
            </select>
            <select className="select-field" aria-label="Filter by date" value={ui.dateFilter} onChange={(e: any) => { ui.dateFilter = e.target.value; update(); }}>
                {['All dates', 'Today', 'This month', 'Next 7 days'].map(t => <option key={t}>{t}</option>)}
            </select>
        </div>
    <div className="panel">
            <NoticeTabs all value={ui.tab} setValue={(v) => { ui.tab = v; update(); }}/>
            {rows.length ? <NoticesTable rows={rows}/> : <TableEmpty reset={() => {
                ui.tab = 'All';
                ui.search = '';
                ui.typeFilter = 'All types';
                ui.dateFilter = 'All dates';
                update();
            }}/>}
        </div>
    </>;
}
