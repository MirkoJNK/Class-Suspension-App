function SignIn() {
    const available = DEV_ENABLED ? platform.organizations.filter(o => o.status === 'verified' && platform.access.some(m => m.orgId === o.id && m.status === 'Active')) : [];
    return <div className="signin-page"><main className="signin-center">
   <div className="signin-identity">Ready to Go</div>
   <div className="signin-mascot-frame" aria-hidden="true"><svg className="signin-cloud-illustration" viewBox="0 0 160 140" xmlns="http://www.w3.org/2000/svg" focusable="false"><ellipse cx="82" cy="125" rx="43" ry="5" fill="#2359BC" opacity=".10"/><path d="M34 108 C14 105 11 86 21 72 C27 64 35 63 41 63 C39 43 58 31 76 39 C88 11 117 20 122 47 C143 45 152 64 146 82 C153 100 136 111 119 113 C95 117 52 115 34 108Z" fill="#FFFFFF" stroke="#2359BC" strokeWidth="4.5" strokeLinejoin="round"/><g className="signin-cloud-eyes"><ellipse cx="60" cy="85" rx="5" ry="7.5" fill="#202735"/><ellipse cx="104" cy="85" rx="5" ry="7.5" fill="#202735"/></g><path d="M72 97 Q82 107 92 97" fill="none" stroke="#202735" strokeWidth="3.5" strokeLinecap="round"/></svg></div>
   <h1>Admin sign-in</h1>
   <div className="signin-card"><form onSubmit={(e: any) => { e.preventDefault(); if (!ui.loginEmail.trim() || !ui.loginPassword) {
        ui.loginError = 'Enter your email and password.';
    }
    else if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(ui.loginEmail.trim())) {
        ui.loginError = 'Enter a valid email address.';
    }
    else if (FIREBASE_ADMIN_ENABLED) {
        void signInWithFirebase();
        return;
    }
    else {
        ui.loginError = 'An authorized authentication service is not configured.';
    } update(); }}><AppField label="Email address" kind="email" placeholder="name@school.edu" value={ui.loginEmail} onChange={x => { ui.loginEmail = x; ui.loginError = ''; update(); }} required/><div className="form-group"><label className="form-label" htmlFor="admin-password">Password *</label><div style={{ position: 'relative' }}><input id="admin-password" className="field" type={ui.loginVisible ? 'text' : 'password'} autoComplete="current-password" value={ui.loginPassword} placeholder="Enter password" onChange={(e: any) => { ui.loginPassword = e.target.value; ui.loginError = ''; update(); }} style={{ paddingRight: '46px' }}/><button className="mini-btn" type="button" style={{ position: 'absolute', right: '5px', top: '5px', height: '34px' }} aria-label={ui.loginVisible ? 'Hide password' : 'Show password'} onClick={() => { ui.loginVisible = !ui.loginVisible; update(); }}><Icon name={ui.loginVisible ? 'eyeoff' : 'eye'}/></button></div></div>{ui.loginError && <div className="flash-error" role="alert">{ui.loginError}</div>}<button type="submit" className="primary-btn" style={{ width: '100%' }} disabled={ui.loginBusy}>{ui.loginBusy ? 'Please wait…' : 'Sign in'}</button></form></div>
   {DEV_ENABLED && <div className="developer-entry"><h2>Local design review</h2><div className="development-list">{available.map(o => <button key={o.id} className="secondary-btn" onClick={() => activateDevelopmentSession(o.id)}>{o.name} <span>{o.type === 'lgu' ? 'LGU' : 'School'}</span></button>)}<button className="secondary-btn" onClick={() => activateDevelopmentSession('system')}>System Administrator</button></div><p>Only local records change. This is not real admin access.</p></div>}
 </main></div>;
}
function AccessDenied() {
    return <div className="access-denied">
        <h1>Page not available</h1>
        <p>This page isn't available for your account.</p>
        <Btn onClick={() => go(permittedRoutes()[0], true)}>Return to workspace</Btn>
    </div>;
}
