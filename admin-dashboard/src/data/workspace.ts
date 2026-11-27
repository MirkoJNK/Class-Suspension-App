function initialStore(): Store {
    const t = new Date().toISOString();
    const campus: Campus[] = [
        {
            id: 'usc-talamban',
            name: 'Talamban',
            city: 'Cebu City',
            jurisdictionId: 'ph-cebu-city',
            levels: ['College', 'Graduate'],
            followers: 8120,
            active: true
        },
        {
            id: 'usc-downtown',
            name: 'Downtown',
            city: 'Cebu City',
            jurisdictionId: 'ph-cebu-city',
            levels: ['College', 'Graduate'],
            followers: 3410,
            active: true
        },
        {
            id: 'usc-north',
            name: 'North (legacy archive)',
            city: 'Cebu City',
            levels: ['Pre-school', 'Elementary', 'Junior High', 'Senior High'],
            followers: 650,
            active: false
        },
        {
            id: 'usc-south',
            name: 'South (legacy archive)',
            city: 'Cebu City',
            levels: ['Pre-school', 'Elementary', 'Junior High', 'Senior High'],
            followers: 300,
            active: false
        },
        {
            id: 'usc-south-higher-ed-v16',
            name: 'South',
            city: 'Cebu City',
            jurisdictionId: '0730600000',
            geoMappingVersion: GEO_DIRECTORY_VERSION,
            levels: ['College', 'Graduate'],
            followers: 0,
            active: true
        }
    ];
    const make = (id: string, title: string, type: NoticeType, reason: string, campuses: string[], levels: string[], mode: string, from: string, until: string, lifecycle: Lifecycle, details: string): Notice => ({
        id,
        title,
        type,
        reason,
        otherReason: '',
        details,
        campusIds: campuses,
        levels,
        mode,
        window: 'Custom',
        effectiveFrom: from,
        effectiveUntil: until,
        sourceUrl: '',
        publishAt: '',
        publishedAt: lifecycle === 'draft' ? '' : phtAt(0, 5, 42),
        createdAt: phtAt(-1, 17),
        updatedAt: phtAt(0, 6, 10),
        lifecycle,
        version: 1,
        revisions: [{ version: 1, at: t, actor: 'Maria Santos', summary: 'Created sample record', details }],
        orgId: 'usc-preview'
    });
    const notices: Notice[] = [
        make('notice_emergency', 'Talamban campus closed', 'Emergency', 'Flooding', ['usc-talamban'], ['College', 'Graduate'], 'Face-to-face', phtAt(0, 0), phtAt(0, 23, 59), 'published', 'Campus access is suspended due to flooding. Please stay safe and monitor official updates.'),
        make('notice_suspension', 'No face-to-face classes today', 'Class suspension', 'Heavy rain', ['usc-talamban'], ['College'], 'Face-to-face', phtAt(0, 0), phtAt(0, 23, 59), 'published', 'Face-to-face classes at Talamban are suspended for the listed period.'),
        make('notice_future', 'Online classes tomorrow', 'General notice', 'Other', ['usc-downtown'], ['College'], 'Online', phtAt(1, 8), phtAt(1, 18), 'published', 'College classes will be conducted online tomorrow.'),
        make('notice_draft', 'Campus maintenance reminder', 'General notice', 'Power interruption', ['usc-north'], ['Junior High'], 'All', phtAt(2, 8), phtAt(2, 17), 'draft', 'Maintenance work will take place on campus. Further details will follow.'),
        {
            ...make('notice_schedule', 'Midterm week update', 'General notice', 'Other', ['usc-south'], ['Senior High'], 'All', phtAt(3, 7), phtAt(3, 17), 'scheduled', 'Schedule subject to approval.'),
            publishAt: phtAt(2, 12)
        },
        make('notice_past', 'Classes resumed after maintenance', 'Resumption', 'Power interruption', ['usc-talamban'], ['College'], 'Face-to-face', phtAt(-5, 8), phtAt(-5, 17), 'published', 'Normal classes resumed after the maintenance period.')
    ];
    const events: Activity[] = [
        {
            id: 'event1',
            at: phtAt(0, 6, 30),
            actor: 'Ana Reyes',
            action: 'Posted',
            record: 'Talamban campus closed',
            recordId: 'notice_emergency',
            announcementType: 'Emergency'
        },
        {
            id: 'event2',
            at: phtAt(0, 6, 10),
            actor: 'Maria Santos',
            action: 'Edited',
            record: 'No face-to-face classes today',
            recordId: 'notice_suspension',
            announcementType: 'Class suspension'
        },
        {
            id: 'event3',
            at: phtAt(0, 5, 42),
            actor: 'Maria Santos',
            action: 'Posted',
            record: 'No face-to-face classes today',
            recordId: 'notice_suspension',
            announcementType: 'Class suspension'
        }
    ];
    return {
        version: 1,
        organization: { id: 'usc-preview', name: 'University of San Carlos', type: 'school', isPreview: true },
        campuses: campus,
        announcements: notices,
        members: [
            {
                id: 'm1',
                name: 'Maria Santos',
                email: 'msantos@usc.edu.ph',
                role: 'Owner',
                status: 'Active',
                invitedAt: phtAt(-120, 9)
            },
            {
                id: 'm2',
                name: 'Juan Dela Cruz',
                email: 'jdelacruz@usc.edu.ph',
                role: 'Admin',
                status: 'Active',
                invitedAt: phtAt(-65, 9)
            },
            {
                id: 'm3',
                name: 'Ana Reyes',
                email: 'areyes@usc.edu.ph',
                role: 'Admin',
                status: 'Active',
                invitedAt: phtAt(-30, 9)
            },
            {
                id: 'm4',
                name: 'Pending invitation',
                email: 'lgomez@usc.edu.ph',
                role: 'Admin',
                status: 'Invited',
                invitedAt: phtAt(-1, 9)
            }
        ],
        events,
        sampleReceiptCount: 4186
    };
}
function loadStore(): Store {
    try {
        const raw = localStorage.getItem(APP_KEY);
        if (raw) {
            const data = JSON.parse(raw);
            if (data?.version === 1 && Array.isArray(data.announcements) && Array.isArray(data.campuses) && Array.isArray(data.members) && Array.isArray(data.events))
                return data;
        }
    }
    catch (e) {
        console.warn('Could not read preview data', e);
    }
    return initialStore();
}
function seedPlatform(): PlatformData {
    const today = new Date().toISOString();
    return {
        version: 2,
        organizations: [
            {
                id: 'usc-preview',
                name: 'University of San Carlos',
                displayName: 'USC Official',
                type: 'school',
                schoolSector: 'private',
                verified: true,
                status: 'verified',
                contactEmail: 'msantos@usc.edu.ph',
                ownerName: 'Maria Santos',
                createdAt: today
            },
            {
                id: 'cebu-city-lgu',
                name: 'Cebu City Government',
                displayName: 'Cebu City Government',
                type: 'lgu',
                jurisdictionId: '0730600000',
                verified: true,
                status: 'verified',
                contactEmail: 'lgu.admin@cebu.gov.ph',
                ownerName: 'Cebu City Administrator',
                createdAt: today
            },
            {
                id: 'ctu-cebu-fixture',
                name: 'Cebu Technological University',
                displayName: 'CTU Cebu',
                type: 'school',
                schoolSector: 'public',
                verified: true,
                status: 'verified',
                contactEmail: 'fixture-admin@ctu.example',
                ownerName: 'CTU Test Administrator',
                createdAt: today
            }
        ],
        access: [
            {
                id: 'access-usc',
                orgId: 'usc-preview',
                name: 'Maria Santos',
                email: 'msantos@usc.edu.ph',
                role: 'organization_owner',
                status: 'Active'
            },
            {
                id: 'access-cebu',
                orgId: 'cebu-city-lgu',
                name: 'Cebu City Administrator',
                email: 'lgu.admin@cebu.gov.ph',
                role: 'lgu_admin',
                status: 'Active'
            },
            {
                id: 'access-ctu',
                orgId: 'ctu-cebu-fixture',
                name: 'CTU Test Administrator',
                email: 'fixture-admin@ctu.example',
                role: 'organization_owner',
                status: 'Active'
            }
        ],
        events: []
    };
}
function organizationAccountStatus(o: Organization): 'Active' | 'Suspended' {
    return o.status === 'suspended' || (o.accountStatus !== undefined && o.accountStatus !== 'active') || !['pending', 'verified', 'suspended'].includes(o.status) ? 'Suspended' : 'Active';
}
function normalizedOrganization(o: Organization): Organization {
    if (o.id === 'ctu-cebu-fixture')
        o = { ...o, name: 'Cebu Technological University' };
    const verified = o.verificationStatus === 'verified' || (o.verificationStatus === undefined && !!o.verified);
    const active = organizationAccountStatus(o) === 'Active';
    return {
        ...o,
        jurisdictionId: canonicalGeo(o.jurisdictionId) || o.jurisdictionId,
        schoolSector: o.schoolSector || (o.id === 'usc-preview' ? 'private' : undefined),
        displayName: (o.displayName || o.name).trim(),
        verified,
        verificationStatus: verified ? 'verified' : 'pending',
        accountStatus: active ? 'active' : 'suspended',
        status: active ? (verified ? 'verified' : 'pending') : 'suspended'
    };
}
function orgActiveVerified(o: Organization) {
    return o.accountStatus !== 'suspended' && o.status === 'verified' && o.verificationStatus === 'verified';
}
function loadPlatform(): PlatformData {
    try {
        const raw = localStorage.getItem(DIRECTORY_KEY);
        if (raw) {
            const data = JSON.parse(raw);
            if (data?.version === 2 && Array.isArray(data.organizations) && Array.isArray(data.access) && Array.isArray(data.events)) {
                const migrated = {
                    ...data,
                    organizations: [
                        ...data.organizations.map(normalizedOrganization),
                        ...seedPlatform().organizations.filter(f => f.id === 'ctu-cebu-fixture' && !data.organizations.some((o: Organization) => o.id === f.id)).map(normalizedOrganization)
                    ],
                    access: [
                        ...data.access,
                        ...seedPlatform().access.filter(f => f.id === 'access-ctu' && !data.access.some((o: PlatformMember) => o.id === f.id))
                    ]
                };
                // Persist only a real change. A second load does not rewrite the directory or trigger a storage loop.
                if (JSON.stringify(migrated) !== JSON.stringify(data)) {
                    try {
                        localStorage.setItem(DIRECTORY_KEY, JSON.stringify(migrated));
                    }
                    catch { }
                }
                return migrated;
            }
        }
    }
    catch { }
    return { ...seedPlatform(), organizations: seedPlatform().organizations.map(normalizedOrganization) };
}
let platform: PlatformData = loadPlatform();
function savePlatform(): boolean {
    try {
        localStorage.setItem(DIRECTORY_KEY, JSON.stringify(platform));
        return true;
    }
    catch {
        return false;
    }
}
function platformAudit(action: string, record: string) {
    platform = {
        ...platform,
        events: [
            {
                id: randomId('platform_event'),
                at: new Date().toISOString(),
                actor: session?.displayName || 'System Administrator',
                action,
                record
            },
            ...platform.events
        ]
    };
}
function seedLGUStore(): Store {
    const st = initialStore();
    const now = new Date().toISOString();
    st.organization = {
        id: 'cebu-city-lgu',
        name: 'Cebu City Government',
        type: 'lgu',
        jurisdictionId: '0730600000',
        verified: true,
        isPreview: true
    };
    st.campuses = [];
    st.announcements = [{
            id: 'lgu-cebu-suspension',
            orgId: 'cebu-city-lgu',
            title: 'City-wide classes suspended',
            type: 'Class suspension',
            reason: 'Heavy rain',
            otherReason: '',
            details: 'All classes for the selected education levels at covered Cebu City schools are suspended for the stated period.',
            campusIds: [],
            jurisdictionId: '0730600000',
            schoolSectors: ['public', 'private'],
            arrangement: 'full_suspension',
            scope: {
                kind: 'lgu',
                organizationId: 'cebu-city-lgu',
                jurisdictionId: '0730600000',
                levelIds: ['College', 'Senior High', 'Junior High'],
                deliveryMode: 'All',
                schoolSectors: ['public', 'private']
            },
            levels: ['College', 'Senior High', 'Junior High'],
            mode: 'All',
            window: 'Custom',
            effectiveFrom: phtAt(0, 0),
            effectiveUntil: phtAt(0, 23, 59),
            sourceUrl: '',
            publishAt: '',
            publishedAt: phtAt(0, 5, 35),
            createdAt: phtAt(0, 5, 20),
            updatedAt: phtAt(0, 5, 35),
            lifecycle: 'published',
            version: 1,
            revisions: [{
                    version: 1,
                    at: now,
                    actor: 'Cebu City Administrator',
                    summary: 'Posted',
                    details: 'Class suspension for Cebu City'
                }]
        }];
    st.events = [{
            id: 'lgu-event',
            at: phtAt(0, 5, 35),
            actor: 'Cebu City Administrator',
            action: 'Posted',
            record: 'City-wide classes suspended',
            recordId: 'lgu-cebu-suspension',
            announcementType: 'Class suspension'
        }];
    st.members = [{
            id: 'lgu-owner',
            name: 'Cebu City Administrator',
            email: 'lgu.admin@cebu.gov.ph',
            role: 'Owner',
            status: 'Active',
            invitedAt: now
        }];
    st.sampleReceiptCount = 0;
    return st;
}
function seedCTUStore(): Store {
    const st = initialStore();
    st.organization = {
        id: 'ctu-cebu-fixture',
        name: 'Cebu Technological University',
        type: 'school',
        isPreview: true
    };
    st.campuses = [{
            id: 'ctu-cebu-main',
            name: 'Main Campus',
            city: 'Cebu City',
            jurisdictionId: '0730600000',
            geoMappingVersion: GEO_DIRECTORY_VERSION,
            levels: ['College', 'Graduate'],
            followers: 0,
            active: true
        }];
    st.announcements = [];
    st.members = [{
            id: 'ctu-owner',
            name: 'CTU Test Administrator',
            email: 'fixture-admin@ctu.example',
            role: 'Owner',
            status: 'Active',
            invitedAt: new Date().toISOString()
        }];
    st.events = [];
    return st;
}
function migratedNotice(n: Notice, orgId: string, kind: OrgKind, jurisdictionId?: string): Notice {
    const scope: AnnouncementScope = n.scope || (kind === 'lgu' ? {
        kind: 'lgu',
        organizationId: orgId,
        jurisdictionId: canonicalGeo(jurisdictionId || n.jurisdictionId) || '',
        levelIds: [...n.levels],
        deliveryMode: n.mode,
        schoolSectors: n.schoolSectors
    } : {
        kind: 'school',
        organizationId: orgId,
        campusIds: [...n.campusIds],
        levelIds: [...n.levels],
        deliveryMode: n.mode
    });
    return {
        ...n,
        orgId,
        scope: scope.kind === 'lgu' ? {
            ...scope,
            jurisdictionId: canonicalGeo(scope.jurisdictionId) || scope.jurisdictionId,
            schoolSectors: scope.schoolSectors || n.schoolSectors
        } : scope,
        jurisdictionId: kind === 'lgu' ? canonicalGeo(jurisdictionId) : undefined,
        schoolSectors: scope.kind === 'lgu' ? scope.schoolSectors || n.schoolSectors : undefined,
        modelVersion: n.modelVersion || undefined
    }; // Legacy mode and effective dates retain their exact historical meaning.
}
// v1.6 local fixture migration. Only known seeded IDs are changed; old campus IDs and
// published scope references are never reassigned. Idempotent across reloads/tabs.
function migrateFixtureV16(store: Store, id: string): Store {
    if (store.fixtureMigrationVersion === 16)
        return store;
    if (id !== 'usc-preview' && id !== 'ctu-cebu-fixture')
        return store;
    const campuses = store.campuses.map(c => {
        if (id === 'usc-preview') {
            if (c.id === 'usc-talamban' || c.id === 'usc-downtown')
                return {
                    ...c,
                    city: 'Cebu City',
                    jurisdictionId: '0730600000',
                    levels: ['College', 'Graduate'],
                    active: true
                };
            if (c.id === 'usc-north' || c.id === 'usc-south')
                return {
                    ...c,
                    name: c.name.includes('(legacy archive)') ? c.name : c.name + ' (legacy archive)',
                    active: false
                };
        }
        if (id === 'ctu-cebu-fixture' && c.id === 'ctu-cebu-main')
            return {
                ...c,
                name: 'Main Campus',
                city: 'Cebu City',
                jurisdictionId: '0730600000',
                levels: ['College', 'Graduate'],
                active: true
            };
        return c;
    });
    if (id === 'usc-preview' && !campuses.some(c => c.id === 'usc-south-higher-ed-v16')) {
        campuses.push({
            id: 'usc-south-higher-ed-v16',
            name: 'South',
            city: 'Cebu City',
            jurisdictionId: '0730600000',
            geoMappingVersion: GEO_DIRECTORY_VERSION,
            levels: ['College', 'Graduate'],
            followers: 0,
            active: true
        });
    }
    // Keep audit/version/history intact. Migration metadata is a single stable marker.
    return { ...store, fixtureMigrationVersion: 16, campuses };
}
function loadWorkspaceStore(id: string): Store {
    const org = platform.organizations.find(x => x.id === id);
    if (!org)
        throw Error('Unknown organization');
    let saved: Store | undefined;
    try {
        const raw = localStorage.getItem(ORG_KEY_PREFIX + id) || (id === 'usc-preview' ? localStorage.getItem(APP_KEY) : null);
        if (raw) {
            const obj = JSON.parse(raw);
            if (Array.isArray(obj.announcements) && Array.isArray(obj.campuses) && Array.isArray(obj.members) && Array.isArray(obj.events))
                saved = obj;
        }
    }
    catch { }
    const rawBase = saved || (id === 'usc-preview' ? initialStore() : id === 'cebu-city-lgu' ? seedLGUStore() : id === 'ctu-cebu-fixture' ? seedCTUStore() : {
        version: 1,
        organization: { id, name: org.name, type: org.type, isPreview: true },
        campuses: [],
        announcements: [],
        members: [],
        events: [],
        sampleReceiptCount: 0
    } as Store);
    const base = migrateFixtureV16(rawBase, id);
    if (saved && base !== rawBase) {
        try {
            localStorage.setItem(ORG_KEY_PREFIX + id, JSON.stringify(base));
            if (id === 'usc-preview')
                localStorage.setItem(APP_KEY, JSON.stringify(base));
        }
        catch { }
    }
    return {
        ...base,
        organization: {
            id,
            name: org.name,
            type: org.type,
            jurisdictionId: org.jurisdictionId,
            isPreview: true,
            verified: org.verified
        },
        campuses: base.campuses.map(c => ({
            ...c,
            jurisdictionId: canonicalGeo(c.jurisdictionId || c.city),
            geoMappingVersion: canonicalGeo(c.jurisdictionId || c.city) ? GEO_DIRECTORY_VERSION : c.geoMappingVersion,
            active: id === 'usc-preview' && ['usc-north', 'usc-south'].includes(c.id) ? false : c.active
        })),
        announcements: base.announcements.map(n => migratedNotice(n, id, org.type, org.jurisdictionId))
    };
}
function loadSession(): AdminSession | null {
    if (!DEV_ENABLED)
        return null;
    try {
        const raw = sessionStorage.getItem(ACCESS_KEY);
        if (!raw)
            return null;
        const value = JSON.parse(raw) as AdminSession;
        if (value.devOnly !== true || !value.uid || !value.displayName)
            return null;
        if (value.role === 'system_admin')
            return value;
        const member = platform.access.find(x => x.id === value.uid && x.orgId === value.orgId && x.status === 'Active');
        const org = platform.organizations.find(x => x.id === value.orgId && x.status === 'verified');
        return member && org ? value : null;
    }
    catch {
        return null;
    }
}
let session: AdminSession | null = loadSession();
let db: Store = session?.orgId ? loadWorkspaceStore(session.orgId) : loadStore();
function persist() {
    try {
        localStorage.setItem(ORG_KEY_PREFIX + db.organization.id, JSON.stringify(db));
        if (db.organization.id === 'usc-preview')
            localStorage.setItem(APP_KEY, JSON.stringify(db));
    }
    catch (e) {
        toast('Could not save changes on this device.', 'error');
    }
}
function audit(action: string, record: string, recordId: string) {
    db.events.unshift({
        id: randomId('audit'),
        at: new Date().toISOString(),
        actor: session?.displayName || 'Maria Santos',
        action,
        record,
        recordId
    });
}
function announcementActivity(action: string, n: Notice): Activity {
    return {
        id: randomId('audit'),
        at: n.updatedAt,
        actor: session?.displayName || 'Maria Santos',
        action,
        record: n.title,
        recordId: n.id,
        announcementType: n.type,
        noticeVersion: n.version
    };
}
function auditType(a: Activity): string {
    return ['Posted', 'Edited', 'Scheduled', 'Saved draft', 'Cancelled'].includes(a.action) && NOTICE_TYPES.includes(a.announcementType as NoticeType) ? a.announcementType! : '—';
}
