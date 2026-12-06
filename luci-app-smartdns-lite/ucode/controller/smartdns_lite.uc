// Copyright 2018-2025 Nick Peng <pymumu@gmail.com>
// Licensed to the public under the GPL-3.0-or-later license.

import { stat, mkdir, basename, open, readfile, writefile } from 'fs';
import { connect } from 'ubus';
import { cursor } from 'uci';
import { translate } from 'luci.core';

const CONF = 'smartdns-lite';
const SECTION = 'smartdns-lite';	// section *type*: the shipped config declares an anonymous section
const BASE_DIR = '/etc/smartdns-lite';
const DOMAIN_DIR = BASE_DIR + '/domain-set';
const IP_DIR = BASE_DIR + '/ip-set';
const CUSTOM_CONF = BASE_DIR + '/custom.conf';
const INIT_SCRIPT = '/etc/init.d/smartdns-lite';
const UI_PLUGIN = '/usr/lib/smartdns_ui.so';

const SERVER_PATTERN = /^(https?|udp|tcp|tls|quic|h3):\/\/[0-9a-zA-Z.\[\]:]+(\/[^\s]*)?(\s+-\S+)*$/;
const CLIENT_PATTERN = /^((((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9]))(\/(3[0-2]|[12]?[0-9]))?|(([0-9a-fA-F]{0,4}:){2,7}[0-9a-fA-F]{0,4})(\/(12[0-8]|1[01][0-9]|[1-9]?[0-9]))?|([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2})$/;
const IP_PATTERN = /^((((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9]))|(([0-9a-fA-F]{0,4}:){2,7}[0-9a-fA-F]{0,4}))$/;
const NFTSET_PATTERN = /^#[46]:[a-zA-Z0-9_-]+#[a-zA-Z0-9_-]+#[a-zA-Z0-9_-]+$/;

const FLAGS = [
	'enabled',
	'tcp_server',
	'dualstack_ip_selection',
	'prefetch_domain',
	'serve_expired',
	'cache_persist',
	'resolve_local_hostnames',
	'mdns_lookup',
	'force_aaaa_soa',
	'force_https_soa',
	'ui',
	'pc_enabled',
	'rules_enabled',
	'rules_force_aaaa_soa',
	'rules_force_https_soa',
	'use_internal_rules',
	'cloudflare_enabled',
	'enable_audit_log'
];

const SCALARS = [
	'server_mode',
	'port',
	'speed_check_mode',
	'response_mode',
	'cache_size',
	'cache_file',
	'rr_ttl',
	'rr_ttl_min',
	'rr_ttl_max',
	'ui_port',
	'ui_data_dir',
	'ui_log_max_age',
	'ad_block_file',
	'pc_client_addr_file',
	'pc_block_file',
	'rules_domain_file',
	'rules_speed_check_mode',
	'rules_nftset_name',
	'tproxy_server_port',
	'cloudflare_cdn_ip_file',
	'log_level',
	'log_output_mode',
	'log_size',
	'log_num',
	'log_file',
	'audit_log_output_mode',
	'audit_log_size',
	'audit_log_num',
	'audit_log_file'
];

const LISTS = [
	'servers',
	'pc_client_addr',
	'pc_servers',
	'rules_servers',
	'cloudflare_ip_alias'
];

const UPLOADS = {
	ad_block_file_upload: { key: 'ad_block_file', dir: DOMAIN_DIR },
	pc_client_addr_file_upload: { key: 'pc_client_addr_file', dir: IP_DIR },
	pc_block_file_upload: { key: 'pc_block_file', dir: DOMAIN_DIR },
	rules_domain_file_upload: { key: 'rules_domain_file', dir: DOMAIN_DIR },
	cloudflare_cdn_ip_file_upload: { key: 'cloudflare_cdn_ip_file', dir: IP_DIR }
};

const DEFAULTS = {
	enabled: '0',
	server_mode: 'main',
	port: '6053',
	tcp_server: '1',
	speed_check_mode: 'tcp-syn:443,tcp-syn:80,ping',
	response_mode: 'first-ping',
	dualstack_ip_selection: '0',
	prefetch_domain: '1',
	serve_expired: '1',
	cache_size: '8000',
	cache_persist: '0',
	cache_file: '/etc/smartdns-lite/smartdns.cache',
	rr_ttl: '',
	rr_ttl_min: '600',
	rr_ttl_max: '',
	resolve_local_hostnames: '1',
	mdns_lookup: '1',
	force_aaaa_soa: '0',
	force_https_soa: '1',
	ui: '0',
	ui_port: '6080',
	ui_data_dir: '/var/lib/smartdns-lite',
	ui_log_max_age: '30',
	ad_block_file: '',
	pc_enabled: '0',
	pc_client_addr_file: '',
	pc_block_file: '',
	rules_enabled: '0',
	rules_domain_file: '',
	rules_speed_check_mode: '',
	rules_force_aaaa_soa: '0',
	rules_force_https_soa: '1',
	use_internal_rules: '0',
	rules_nftset_name: '',
	tproxy_server_port: '',
	cloudflare_enabled: '0',
	cloudflare_cdn_ip_file: '',
	log_level: 'off',
	log_output_mode: 'syslog',
	log_size: '64K',
	log_num: '1',
	log_file: '',
	enable_audit_log: '0',
	audit_log_output_mode: 'file',
	audit_log_size: '64K',
	audit_log_num: '1',
	audit_log_file: ''
};

const uci = cursor();
const ubus = connect();

function T(msgid) {
	const translated = translate(msgid);

	return translated ?? msgid;
}

function to_list(value) {
	if (value == null || value == '')
		return [];

	return type(value) == 'array' ? value : [ value ];
}

let section_id = null;

/*
 * The shipped /etc/config/smartdns-lite declares an anonymous section
 * ("config smartdns-lite"), so there is no stable name to address it by:
 * libuci resolves plain section identifiers by name only (it compares the
 * element name, which for anonymous sections is a generated "cfgXXXX" id),
 * while get_first() and "@type[0]" resolve by section type. Resolve the real
 * section id once per request and use it for every get/set/delete, otherwise
 * reads silently fall back to the defaults and writes create a second,
 * unrelated section that the init script never evaluates.
 */
function section() {
	if (section_id == null) {
		uci.load(CONF);

		section_id = uci.get_first(CONF, SECTION) ?? false;
	}

	return section_id || null;
}

function get(key, fallback) {
	const sid = section();
	const value = sid ? uci.get(CONF, sid, key) : null;

	if (value == null || value == '')
		return fallback ?? '';

	return value;
}

function as_list(key) {
	const sid = section();

	return sid ? to_list(uci.get(CONF, sid, key)) : [];
}

function ensure_dir(path) {
	const info = stat(path);

	if (info?.type != 'directory')
		mkdir(path, 493);
}

function ensure_dirs() {
	ensure_dir(BASE_DIR);
	ensure_dir(DOMAIN_DIR);
	ensure_dir(IP_DIR);
}

function load_values() {
	const values = {};

	for (let key in FLAGS)
		values[key] = get(key, DEFAULTS[key] ?? '0');

	for (let key in SCALARS)
		values[key] = get(key, DEFAULTS[key] ?? '');

	for (let key in LISTS)
		values[key] = as_list(key);

	values.custom_conf = readfile(CUSTOM_CONF) ?? '';

	return values;
}

function collect_form(http) {
	const form = {};
	const uploaded = {};
	const upload_errors = {};

	http.setfilehandler((meta, chunk, eof) => {
		if (type(meta) != 'object' || !meta.name || !meta.file)
			return;

		const spec = UPLOADS[meta.name];

		if (!spec)
			return;

		let file = uploaded[spec.key];

		if (!file) {
			const name = basename(meta.file);

			if (!name)
				return;

			if (!match(name, /^[A-Za-z0-9._-]+$/) || name == '.' || name == '..') {
				upload_errors[spec.key] = T('Invalid file name');
				return;
			}

			ensure_dir(spec.dir);

			const handle = open(spec.dir + '/' + name, 'w');

			if (!handle) {
				upload_errors[spec.key] = T('Unable to store uploaded file');
				return;
			}

			file = uploaded[spec.key] = {
				name: name,
				path: spec.dir + '/' + name,
				handle: handle
			};

			form[spec.key] = file.path;
		}

		if (chunk && length(chunk) && file.handle)
			file.handle.write(chunk);

		if (eof && file.handle) {
			file.handle.close();
			file.handle = null;
		}
	});

	for (let key in FLAGS)
		form[key] = http.formvalue(key) == '1' ? '1' : '0';

	for (let key in SCALARS)
		form[key] = trim('' + (http.formvalue(key) ?? ''));

	for (let key in LISTS) {
		const items = to_list(http.formvalue(key + '[]'));
		const values = [];

		for (let i = 0; i < length(items); i++) {
			const item = trim('' + (items[i] ?? ''));

			if (item != '')
				push(values, item);
		}

		form[key] = values;
	}

	form.custom_conf = http.formvalue('custom_conf') ?? '';

	for (let key in SCALARS) {
		if (type(form[key]) != 'string')
			form[key] = '';
	}

	for (let key, file in uploaded) {
		if (file?.path != null)
			form[key] = file.path;
	}

	/* Only keep the stored path when the field was not submitted at all (e.g.
	 * a stale page cached before the path input got its name attribute).
	 * An explicitly emptied field clears the reference on purpose. */
	for (let name, spec in UPLOADS) {
		if (form[spec.key] == '' && http.formvalue(spec.key) == null)
			form[spec.key] = get(spec.key, DEFAULTS[spec.key] ?? '');
	}

	return { form: form, upload_errors: upload_errors };
}

function valid_uint(value) {
	return match(value, /^\d+$/);
}

function valid_port(value) {
	if (!match(value, /^\d+$/))
		return false;

	const port = +value;

	return port >= 1 && port <= 65535;
}

function valid_server(value) {
	return !!match(value, SERVER_PATTERN);
}

function valid_client(value) {
	if (!match(value, CLIENT_PATTERN))
		return false;

	/* The IPv6 alternative cannot tell a truncated MAC (five groups) from a
	 * compressed address, so double-check plain hex forms: only six groups
	 * (MAC) or eight groups (full IPv6) are accepted without "::". */
	const addr = split(value, '/')[0];

	if (match(addr, /:/) && !match(addr, /\./) && !match(addr, /::/)) {
		const groups = length(split(addr, ':'));

		if (groups != 6 && groups != 8)
			return false;
	}

	return true;
}

function valid_ip(value) {
	return !!match(value, IP_PATTERN);
}

function valid_speed_check(mode) {
	mode = trim(mode ?? '');

	if (mode == '' || mode == 'none')
		return true;

	const parts = split(mode, ',');

	for (let i = 0; i < length(parts); i++) {
		const item = trim(parts[i]);

		if (item == '' || item == 'ping' || item == 'none')
			continue;

		const m = match(item, /^(tcp|tcp-syn|udp|udp-syn):(\d+)$/);

		if (!m || +m[2] < 1 || +m[2] > 65535)
			return false;
	}

	return true;
}

function validate(form) {
	const errors = {};
	const mode = form.server_mode;

	if (mode != 'main' && !valid_port(form.port))
		errors.port = T('Please enter a valid port number (1-65535).');

	if (!valid_speed_check(form.speed_check_mode))
		errors.speed_check_mode = T('Speed check mode is invalid.');

	if (!valid_speed_check(form.rules_speed_check_mode))
		errors.rules_speed_check_mode = T('Speed check mode is invalid.');

	for (let i = 0; i < length(form.servers); i++) {
		if (!valid_server(form.servers[i])) {
			errors.servers = sprintf(T('Invalid server address: %s'), form.servers[i]);
			break;
		}
	}

	for (let i = 0; i < length(form.pc_servers); i++) {
		if (!valid_server(form.pc_servers[i])) {
			errors.pc_servers = sprintf(T('Invalid server address: %s'), form.pc_servers[i]);
			break;
		}
	}

	for (let i = 0; i < length(form.rules_servers); i++) {
		if (!valid_server(form.rules_servers[i])) {
			errors.rules_servers = sprintf(T('Invalid server address: %s'), form.rules_servers[i]);
			break;
		}
	}

	for (let i = 0; i < length(form.pc_client_addr); i++) {
		if (!valid_client(form.pc_client_addr[i])) {
			errors.pc_client_addr = T('Client address format error, please input IP address or MAC address.');
			break;
		}
	}

	for (let i = 0; i < length(form.cloudflare_ip_alias); i++) {
		if (!valid_ip(form.cloudflare_ip_alias[i])) {
			errors.cloudflare_ip_alias = T('Please enter a valid IP address.');
			break;
		}
	}

	if (form.pc_enabled == '1' && mode != 'main')
		errors.pc_enabled = T('Parental control feature is only available in Main DNS mode.');

	if (form.ui == '1') {
		if (!valid_port(form.ui_port))
			errors.ui_port = T('Please enter a valid port number (1-65535).');

		if (!valid_uint(form.ui_log_max_age))
			errors.ui_log_max_age = T('Please enter a valid number.');
	}

	if (form.cache_size != '' && !valid_uint(form.cache_size))
		errors.cache_size = T('Please enter a valid number.');

	if (form.rr_ttl != '' && !valid_uint(form.rr_ttl))
		errors.rr_ttl = T('Please enter a valid number.');

	if (form.rr_ttl_min != '' && !valid_uint(form.rr_ttl_min))
		errors.rr_ttl_min = T('Please enter a valid number.');

	if (form.rr_ttl_max != '' && !valid_uint(form.rr_ttl_max))
		errors.rr_ttl_max = T('Please enter a valid number.');

	/* the path inputs are editable, so the value may have been typed by hand */
	for (let name, spec in UPLOADS) {
		const value = form[spec.key] ?? '';

		if (value != '' && !match(value, /^\/[^\r\n]*$/))
			errors[spec.key] = T('File path must be an absolute path.');
	}

	if (form.use_internal_rules == '1') {
		if (!valid_port(form.tproxy_server_port))
			errors.tproxy_server_port = T('Please enter a valid port number (1-65535).');
	}
	else if (form.rules_nftset_name != '') {
		const sets = split(form.rules_nftset_name, ',');

		for (let i = 0; i < length(sets); i++) {
			const set = trim(sets[i]);

			if (set != '' && !match(set, NFTSET_PATTERN)) {
				errors.rules_nftset_name = T('NFTset name format error, format: [#[46]:[family#table#set]]');
				break;
			}
		}
	}

	return errors;
}

function store(form) {
	ensure_dirs();

	let sid = section();

	if (!sid)
		sid = section_id = uci.add(CONF, SECTION);

	if (!sid)
		return false;

	for (let key in FLAGS)
		uci.set(CONF, sid, key, form[key] == '1' ? '1' : '0');

	for (let key in SCALARS) {
		const value = trim('' + (form[key] ?? ''));

		if (value == '')
			uci.delete(CONF, sid, key);
		else
			uci.set(CONF, sid, key, value);
	}

	for (let key in LISTS) {
		const values = form[key] ?? [];

		if (!length(values))
			uci.delete(CONF, sid, key);
		else
			uci.set(CONF, sid, key, values);
	}

	uci.commit(CONF);

	const custom = trim(replace(form.custom_conf ?? '', /\r\n/g, '\n'));

	writefile(CUSTOM_CONF, length(custom) ? custom + '\n' : '');

	return true;
}

function service_status(http) {
	let running = false;

	try {
		const info = ubus.call('service', 'list', { name: CONF });

		for (let name, instance in (info?.[CONF]?.instances ?? {}))
			if (instance?.running == true) {
				running = true;
				break;
			}
	}
	catch (e) {
		running = false;
	}

	const has_ui = stat(UI_PLUGIN)?.type == 'file';
	const ui_enabled = get('ui', '0') == '1';
	const host = replace(http.getenv('HTTP_HOST') ?? http.getenv('SERVER_NAME') ?? '', /:\d+$/, '');
	const proto = http.getenv('HTTPS') ? 'https' : 'http';

	/* the init script records what it actually applied, prefer that over the
	 * configured mode/port which may not have been applied yet */
	const mode = get('applied_mode', get('server_mode', 'main'));
	const port = get('applied_port', get('port', DEFAULTS.port));

	let forward_failure = false;

	if (mode == 'dnsmasq_upstream' && port != '53') {
		const servers = to_list(uci.get('dhcp', '@dnsmasq[0]', 'server'));
		const wanted = '127.0.0.1#' + port;

		forward_failure = true;

		for (let i = 0; i < length(servers); i++) {
			if (servers[i] == wanted) {
				forward_failure = false;
				break;
			}
		}
	}

	return {
		running: running,
		enabled: get('enabled', '0'),
		ui_enable: get('ui', '0'),
		has_ui: has_ui,
		ui_url: (has_ui && ui_enabled) ? (proto + '://' + host + ':' + get('ui_port', DEFAULTS.ui_port) + '/') : '',
		forward_failure: forward_failure
	};
}

function notice(http) {
	if (http.formvalue('saved') == '1')
		return T('Configuration has been saved.');

	if (http.formvalue('restarted') == '1')
		return T('SmartDNS Lite service has been restarted.');

	return null;
}

function render_index(form, errors) {
	const status = service_status(http);

	include('smartdns-lite/index', {
		form: form,
		errors: errors,
		notice: (length(keys(errors)) == 0) ? notice(http) : null,
		status: status,
		has_ui: status.has_ui
	});
}

export function index() {
	render_index(load_values(), {});
}

export function save() {
	const collected = collect_form(http);
	const form = collected.form;
	const errors = validate(form);

	for (let key, message in collected.upload_errors)
		errors[key] = message;

	if (length(keys(errors)) > 0) {
		render_index(form, errors);
		return;
	}

	store(form);

	system(INIT_SCRIPT + ' restart >/dev/null 2>&1');

	http.redirect(dispatcher.build_url('admin/services/smartdns-lite') + '?saved=1');
}

export function restart() {
	system(INIT_SCRIPT + ' restart >/dev/null 2>&1');

	http.redirect(dispatcher.build_url('admin/services/smartdns-lite') + '?restarted=1');
}

export function status() {
	http.prepare_content('text/html; charset=UTF-8');

	include('smartdns-lite/status', { status: service_status(http) });
}
