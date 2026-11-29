/* Ready to Go Admin v1.8.2. Local-only role-separated preview; official publishing remains disconnected. */
const APP_KEY = 'rtg_admin_preview_v1_0_20261125';
const ACCESS_KEY = 'rtg_admin_dev_session_v1_2';
const DIRECTORY_KEY = 'rtg_admin_dev_directory_v1_2';
const ORG_KEY_PREFIX = 'rtg_admin_dev_org_v1_2_';
const DEV_ENABLED = (window as any).__RTG_DEV_MODE__ === true;
const FIREBASE_ADMIN_ENABLED = (window as any).__RTG_FIREBASE_ADMIN__ === true;
const GEO_DIRECTORY_VERSION = 'PSGC-2026-Q3';
const JURISDICTIONS: ReadonlyArray<{
    id: string;
    name: string;
    kind: string;
    classification: string;
    provinceCode: string | null;
}> = [
    {
        "id": "0702201000",
        "name": "Alcantara",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702202000",
        "name": "Alcoy",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702203000",
        "name": "Alegria",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702204000",
        "name": "Aloguinsan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702205000",
        "name": "Argao",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702206000",
        "name": "Asturias",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702207000",
        "name": "Badian",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702208000",
        "name": "Balamban",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702209000",
        "name": "Bantayan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702210000",
        "name": "Barili",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702211000",
        "name": "Bogo City",
        "kind": "city",
        "classification": "component-city",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702212000",
        "name": "Boljoon",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702213000",
        "name": "Borbon",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702214000",
        "name": "Carcar City",
        "kind": "city",
        "classification": "component-city",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702215000",
        "name": "Carmen",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702216000",
        "name": "Catmon",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0730600000",
        "name": "Cebu City",
        "kind": "city",
        "classification": "highly-urbanized",
        "provinceCode": null
    },
    {
        "id": "0702218000",
        "name": "Compostela",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702219000",
        "name": "Consolacion",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702220000",
        "name": "Cordova",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702221000",
        "name": "Daanbantayan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702222000",
        "name": "Dalaguete",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702223000",
        "name": "Danao City",
        "kind": "city",
        "classification": "component-city",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702224000",
        "name": "Dumanjug",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702225000",
        "name": "Ginatilan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0731100000",
        "name": "Lapu-Lapu City",
        "kind": "city",
        "classification": "highly-urbanized",
        "provinceCode": null
    },
    {
        "id": "0702227000",
        "name": "Liloan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702228000",
        "name": "Madridejos",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702229000",
        "name": "Malabuyoc",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0731300000",
        "name": "Mandaue City",
        "kind": "city",
        "classification": "highly-urbanized",
        "provinceCode": null
    },
    {
        "id": "0702231000",
        "name": "Medellin",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702232000",
        "name": "Minglanilla",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702233000",
        "name": "Moalboal",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702234000",
        "name": "Naga City",
        "kind": "city",
        "classification": "component-city",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702235000",
        "name": "Oslob",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702236000",
        "name": "Pilar",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702237000",
        "name": "Pinamungajan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702238000",
        "name": "Poro",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702239000",
        "name": "Ronda",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702240000",
        "name": "Samboan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702241000",
        "name": "San Fernando",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702242000",
        "name": "San Francisco",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702243000",
        "name": "San Remigio",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702244000",
        "name": "Santa Fe",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702245000",
        "name": "Santander",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702246000",
        "name": "Sibonga",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702247000",
        "name": "Sogod",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702248000",
        "name": "Tabogon",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702249000",
        "name": "Tabuelan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702250000",
        "name": "Talisay City",
        "kind": "city",
        "classification": "component-city",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702251000",
        "name": "Toledo City",
        "kind": "city",
        "classification": "component-city",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702252000",
        "name": "Tuburan",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    },
    {
        "id": "0702253000",
        "name": "Tudela",
        "kind": "municipality",
        "classification": "municipality",
        "provinceCode": "0702200000"
    }
];
const LEGACY_GEO_ALIASES: Record<string, string> = {
    'ph-cebu-city': '0730600000',
    'ph-mandaue-city': '0731300000',
    'ph-naga-cebu': '0702234000',
    'cebu city': '0730600000',
    'city of cebu': '0730600000',
    'mandaue city': '0731300000',
    'naga city': '0702234000',
    'lapu-lapu city': '0731100000',
    'lapu lapu': '0731100000'
};
function geographicSearchText(value: string) { return value.toLowerCase().normalize('NFKD').replace(/[^a-z0-9]/g, ''); }
function canonicalGeo(value: string | undefined): string | undefined {
    if (!value)
        return undefined;
    if (JURISDICTIONS.some(g => g.id === value))
        return value;
    if (LEGACY_GEO_ALIASES[value.toLowerCase()])
        return LEGACY_GEO_ALIASES[value.toLowerCase()];
    const matches = JURISDICTIONS.filter(g => geographicSearchText(g.name) === geographicSearchText(value));
    return matches.length === 1 ? matches[0].id : undefined;
}
function locationLabel(code: string | undefined) {
    return JURISDICTIONS.find(g => g.id === canonicalGeo(code))?.name || 'Location needs confirmation';
}
function searchGeo(query: string) {
    const key = geographicSearchText(query);
    return JURISDICTIONS.filter(g => geographicSearchText(g.name).includes(key) || geographicSearchText(g.name.replace(' City', '')).includes(key));
}
