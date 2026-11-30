const { locations, version } = require('./data/cebu_psgc_2026_09.json');
const { locations: weatherLocations } = require('./data/cebu-weather-locations.json');

const geography = new Map(locations.map(location => [location.id, location.name]));
const schoolRoles = ['organization_owner', 'organization_admin'];
const classTypes = ['Class suspension', 'Partial class suspension', 'Resumption'];

function weatherCoordinates(campus) {
    const { latitude, longitude, jurisdictionId } = campus.data();
    if (Number.isFinite(latitude) && Math.abs(latitude) <= 90 &&
        Number.isFinite(longitude) && Math.abs(longitude) <= 180) {
        return { latitude, longitude };
    }
    const location = Object.hasOwn(weatherLocations, jurisdictionId) ? weatherLocations[jurisdictionId] : null;
    return location ? { latitude: location.latitude, longitude: location.longitude } : {};
}

function campusRecord(doc) {
    const data = doc.data();
    return {
        id: doc.id, name: data.name, city: data.city, levels: data.levels,
        active: data.active === true, followers: data.followers ?? 0,
        ...(data.jurisdictionId ? { jurisdictionId: data.jurisdictionId } : {}),
        ...(data.geoMappingVersion ? { geoMappingVersion: data.geoMappingVersion } : {}),
        ...(data.deletedAt ? { deletedAt: data.deletedAt, deletedBy: data.deletedBy } : {})
    };
}

function createCampusDirectory({ db, RequestError, authorize, membership, levelIds }) {
    async function change(identity, id, input, remove) {
        const name = typeof input.name === 'string' ? input.name.trim().replace(/\s+/g, ' ') : '';
        const city = geography.get(input.jurisdictionId);
        const levels = input.levels;
        if (!remove && (!name || name.length > 120 || !city || !Array.isArray(levels) || !levels.length ||
            new Set(levels).size !== levels.length || levels.some(level => !Object.hasOwn(levelIds, level)))) {
            throw new RequestError(400, 'Enter a campus name, a Cebu location, and valid education levels.');
        }
        return db.runTransaction(async tx => {
            const member = await membership(tx, identity);
            if (!schoolRoles.includes(member?.role)) throw new RequestError(403, 'School administrator access is required.');
            const { ref, org } = await authorize(tx, member);
            const collection = ref.collection('campuses');
            const campusRef = id ? collection.doc(id) : collection.doc();
            const snapshot = id ? await tx.get(campusRef) : null;
            const previous = snapshot?.data();
            if (id && previous?.active !== true) throw new RequestError(404, 'This campus is no longer available.');
            if (!remove) {
                const active = await tx.get(collection.where('active', '==', true));
                if (active.docs.some(doc => doc.id !== id && doc.get('name')?.toLowerCase() === name.toLowerCase())) {
                    throw new RequestError(409, 'An active campus already uses that name.');
                }
            }
            const now = new Date().toISOString();
            const scopeChanges = previous && (remove || previous.jurisdictionId !== input.jurisdictionId ||
                (previous.levels ?? []).some(level => !levels.includes(level)));
            if (scopeChanges) {
                const announcements = await tx.get(ref.collection('announcements'));
                const inUse = announcements.docs.some(doc => {
                    const notice = doc.data().notice;
                    return classTypes.includes(notice?.type) && notice.campusIds?.includes(id) &&
                        (notice.lifecycle === 'scheduled' || notice.lifecycle === 'published' &&
                            (notice.classEffectiveUntil || notice.effectiveUntil) > now);
                });
                if (inUse) throw new RequestError(409, 'This campus is used by an active or scheduled announcement. Update that announcement first.');
                if (geography.has(previous.jurisdictionId) && ['public', 'private'].includes(org.schoolSector)) {
                    const publishers = await tx.get(db.collection('organizations').where('jurisdictionId', '==', previous.jurisdictionId));
                    const governments = publishers.docs.filter(doc => doc.get('type') === 'lgu' &&
                        doc.get('accountStatus') === 'active' && doc.get('verificationStatus') === 'verified');
                    const notices = await Promise.all(governments.map(doc => tx.get(
                        doc.ref.collection('announcements').where('notice.lifecycle', '==', 'published'))));
                    const hasCoverage = notices.some(query => query.docs.some(doc => {
                        const notice = doc.get('notice');
                        const scope = notice.scope;
                        return (notice.type === 'Partial class suspension' || notice.arrangement === 'full_suspension') &&
                            notice.effectiveFrom <= now && now < notice.effectiveUntil && scope?.kind === 'lgu' &&
                            scope.jurisdictionId === previous.jurisdictionId && scope.schoolSectors?.includes(org.schoolSector) &&
                            previous.levels?.some(level => scope.levelIds?.includes(levelIds[level]) &&
                                (remove || previous.jurisdictionId !== input.jurisdictionId || !levels.includes(level)));
                    }));
                    if (hasCoverage) throw new RequestError(409, 'This campus is covered by an active LGU suspension.');
                }
            }
            const data = remove ? { ...previous, active: false, deletedAt: now, deletedBy: member.name } : {
                name, city, jurisdictionId: input.jurisdictionId, geoMappingVersion: version,
                levels, active: true, followers: previous?.followers ?? 0
            };
            if (id) tx.update(campusRef, data);
            else tx.create(campusRef, data);
            const eventRef = ref.collection('audit').doc();
            const event = {
                id: eventRef.id, at: now, actor: member.name, actorUid: identity.uid,
                action: remove ? 'Deleted campus' : id ? 'Edited campus' : 'Added campus',
                record: data.name, recordId: campusRef.id
            };
            tx.create(eventRef, event);
            return { campus: { ...data, id: campusRef.id }, event };
        });
    }

    async function list() {
        return db.runTransaction(async tx => {
            const schools = await tx.get(db.collection('organizations').where('type', '==', 'school'));
            const verified = schools.docs.filter(doc => {
                const school = doc.data();
                return school.accountStatus === 'active' && school.verificationStatus === 'verified';
            });
            const result = await Promise.all(verified.map(async doc => {
                const school = doc.data();
                const campuses = await tx.get(doc.ref.collection('campuses').where('active', '==', true));
                return {
                    id: doc.id, name: school.name,
                    ...(['public', 'private'].includes(school.schoolSector) ? { schoolSector: school.schoolSector } : {}),
                    campuses: campuses.docs.map(campus => {
                        const { id, name, city, jurisdictionId, levels } = campusRecord(campus);
                        return { id, name, city, ...(jurisdictionId ? { jurisdictionId } : {}),
                            ...weatherCoordinates(campus),
                            levels: [...new Set((levels ?? []).filter(level => Object.hasOwn(levelIds, level)).map(level => levelIds[level]))], active: true };
                    }).filter(campus => campus.levels.length && campus.name && campus.city)
                };
            }));
            return { schools: result.filter(school => school.campuses.length).sort((a, b) => a.name.localeCompare(b.name)) };
        }, { readOnly: true });
    }

    return { change, list };
}

module.exports = { campusRecord, createCampusDirectory };
