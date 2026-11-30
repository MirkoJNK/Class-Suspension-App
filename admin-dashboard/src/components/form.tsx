function AppField({ label, value, onChange, kind = 'text', placeholder = '', error = '', required = false, disabled = false, updateOnInput = false }: {
    label: string;
    value: string;
    onChange: (value: string) => void;
    kind?: string;
    placeholder?: string;
    error?: string;
    required?: boolean;
    disabled?: boolean;
    updateOnInput?: boolean;
}) {
    const id = label.toLowerCase().replace(/[^a-z]/g, '_');
    const updateValue = (e: any) => onChange(e.target.value);
    return <div className="form-group">
        <label className="form-label" htmlFor={id}>{label}{required ? ' *' : ''}</label>
        <input id={id} className={'field ' + (error ? 'invalid' : '')} type={kind} value={value} placeholder={placeholder} onChange={updateOnInput ? undefined : updateValue} onInput={updateOnInput ? updateValue : undefined} aria-invalid={!!error} aria-describedby={error ? id + '_error' : undefined} disabled={disabled}/>
        {error && <div className="form-error" id={id + '_error'} role="alert">{error}</div>}
    </div>;
}
function FormCheckbox({ checked, onChange, label, disabled = false }: {
    checked: boolean;
    onChange: (value: boolean) => void;
    label: string;
    disabled?: boolean;
    key?: string;
}) {
    return <label className="choice">
        <input type="checkbox" checked={checked} onChange={(e: any) => onChange(e.target.checked)} disabled={disabled}/>
        <span>{label}</span>
    </label>;
}
function GeoPicker({ value, onChange, disabled = false }: {
    value?: string;
    onChange: (code: string) => void;
    disabled?: boolean;
}) {
    const matched = JURISDICTIONS.find(g => g.id === canonicalGeo(value));
    const results = searchGeo(ui.geoQuery);
    const choose = (id: string) => { onChange(id); ui.geoOpen = false; ui.geoQuery = ''; ui.geoFocusIndex = 0; update(); };
    return <div className="form-group geo-picker">
        <label className="form-label" htmlFor="geo-search">City or municipality *</label>
  <div className="geo-control">
            <Icon name="search" size={17}/>
            <input className="field" id="geo-search" role="combobox" type="search" autoComplete="off" aria-autocomplete="list" aria-controls="geo-options" aria-expanded={ui.geoOpen} aria-activedescendant={ui.geoOpen && results[ui.geoFocusIndex] ? 'geo-' + results[ui.geoFocusIndex].id : undefined} disabled={disabled} placeholder="Search Cebu locations" value={ui.geoOpen ? ui.geoQuery : (matched?.name || '')} onFocus={() => {
            if (!ui.geoOpen) {
                ui.geoOpen = true;
                ui.geoQuery = '';
                ui.geoFocusIndex = 0;
                update();
            }
        }} onChange={(e: any) => { ui.geoQuery = e.target.value; ui.geoFocusIndex = 0; ui.geoOpen = true; update(); }} onKeyDown={(e: any) => {
            if (e.key === 'Escape') {
                e.preventDefault();
                ui.geoOpen = false;
                ui.geoQuery = '';
                update();
            }
            else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
                e.preventDefault();
                ui.geoOpen = true;
                ui.geoFocusIndex = Math.max(0, Math.min(results.length - 1, ui.geoFocusIndex + (e.key === 'ArrowDown' ? 1 : -1)));
                update();
            }
            else if (e.key === 'Enter' && ui.geoOpen && results[ui.geoFocusIndex]) {
                e.preventDefault();
                choose(results[ui.geoFocusIndex].id);
            }
        }} onBlur={() => setTimeout(() => {
            if (ui.geoOpen) {
                ui.geoOpen = false;
                ui.geoQuery = '';
                update();
            }
        }, 140)}/>
        </div>
  {ui.geoOpen && !disabled && <div role="listbox" id="geo-options" className="geo-options">
            {results.length ? results.map((g, i) => <button type="button" role="option" aria-selected={i === ui.geoFocusIndex} id={'geo-' + g.id} key={g.id} className={'geo-option ' + (i === ui.geoFocusIndex ? 'focused' : '')} onMouseDown={(e: any) => e.preventDefault()} onClick={() => choose(g.id)}>
                <span>{g.name}</span>
                <small>
                    {g.classification === 'highly-urbanized' ? 'Highly urbanized city' : g.kind === 'city' ? 'City' : 'Municipality'}
                </small>
                {value === g.id && <Icon name="check" size={16}/>}
            </button>) : <div className="geo-empty">No matching location</div>}
        </div>}
  {!matched && value && <div className="form-error" role="alert">Confirm this campus location.</div>}
 </div>;
}
