'use strict';
'require baseclass';
'require fs';
'require ui';

const CMD = '/usr/sbin/r3p-ota';
const SEEN = 'r3p-ota-notice-seen', SKIPPED = 'r3p-ota-notice-skipped';

let done = false;

function ota(cmd) {
	return fs.exec(CMD, [ cmd ]).then(res => (res.code === 0) ? JSON.parse(res.stdout) : null).catch(() => null);
}

function getItem(store, key) {
	try { return window[store].getItem(key); } catch (e) { return null; }
}

function setItem(store, key, value) {
	try { window[store].setItem(key, value); } catch (e) {}
}

function dismiss(msg) {
	msg.classList.add('fade-out');
}

function open() {
	window.location.href = L.url('admin/system/r3p-ota');
}

function updateNotice(n) {
	const rel = n && n.enabled && n.release;
	let msg;

	if (!rel || rel.relation != 'newer' || getItem('localStorage', SKIPPED) == rel.tag || getItem('sessionStorage', SEEN) == rel.tag)
		return;

	setItem('sessionStorage', SEEN, rel.tag);
	msg = ui.addNotification(_('Firmware update available'), [
		E('p', {}, _('%s is out (%s channel); this router runs %s.').format(rel.tag,
			rel.channel == 'stable' ? _('stable') : _('testing'), n.installed || _('a local build'))),
		E('p', {}, [
			E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': open }, _('See what is new…')), ' ',
			E('button', {
				'class': 'btn cbi-button cbi-button-neutral',
				'click': () => { setItem('localStorage', SKIPPED, rel.tag); dismiss(msg); }
			}, _('Skip this release'))
		])
	], 'notice');
}

return baseclass.extend({
	load() {
		if (!done) {
			done = true;
			ota('notice').then(updateNotice);
		}
		return Promise.resolve(null);
	},

	render() {
		return null;
	}
});
