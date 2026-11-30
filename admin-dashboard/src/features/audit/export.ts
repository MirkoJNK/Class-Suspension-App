function saveInvite() {
    if (FIREBASE_ADMIN_ENABLED) {
        void changeFirebaseCoAdmin('invite');
        return;
    }
    if (!isPreview() || !session || session.role === 'system_admin')
        return;
    const email = ui.inviteEmail.trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        ui.inviteError = 'Enter a valid email address.';
        update();
        return;
    }
    if (db.members.some(x => x.email.toLowerCase() === email)) {
        ui.inviteError = 'This email is already in the member or invitation list.';
        update();
        return;
    }
    if (email === 'msantos@usc.edu.ph') {
        ui.inviteError = 'You cannot invite yourself.';
        update();
        return;
    }
    db.members.push({
        id: randomId('member'),
        name: 'Pending invitation',
        email,
        role: 'Admin',
        status: 'Invited',
        invitedAt: new Date().toISOString()
    });
    audit('Invited', email, '');
    persist();
    ui.inviteEmail = '';
    ui.inviteError = '';
    update();
    toast('Invitation recorded locally. No email was sent.');
}
function auditCSV(rows: Activity[]) {
    const fields = ['Date and time (PHT)', 'Admin', 'Action', 'Type', 'Record'];
    const quote = (s: string) => '"' + (/^[\s]*[=+@-]|^[\t\r\n]/.test(s) ? "'" + s : s).replace(/"/g, '""') + '"';
    return '\ufeff' + [
        fields.map(quote).join(','),
        ...rows.map(a => [displayDateTime(a.at), a.actor, a.action, auditType(a), a.record].map(quote).join(','))
    ].join('\r\n');
}
function exportCSV(rows: Activity[]) {
    const content = auditCSV(rows);
    const blob = new Blob([content], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'ready-to-go-audit.csv';
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
    toast('CSV exported.');
}
