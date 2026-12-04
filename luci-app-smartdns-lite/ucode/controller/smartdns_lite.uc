// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2018-2025 Ruilin Peng (Nick) <pymumu@gmail.com>
//
// Server side controller for the ucode based SmartDNS Lite configuration
// page. The page itself is rendered by ucode/template/smartdns-lite/index.ut.

'use strict';

import { stat, mkdir, basename, open, readfile, writefile } from 'fs';
import { connect } from 'ubus';
import { cursor } from 'uci';
import { translate } from 'luci.core';

const CONF = 'smartdns-lite';
const SECTION = 'smartdns-lite';
const BASE_DIR = '/etc/smartdns-lite';
const DOMAIN_DIR = `${BASE_DIR}/domain-set`;
const IP_DIR = `${BASE_DIR}/ip-set`;
const CUSTOM_CONF = `${BASE_DIR}/custom.conf`;
const INIT_SCRIPT = '/etc/init.d/smartdns-lite';
const UI_PLUGIN = '/usr/lib/smartdns_ui.so';

const uci = cursor();
const ubus = connect();

const FLAGS = [
	'enabled', 'dualstack_ip_selection', 'prefetch_domain', 'serve_expired',
	'cache_persist', 'resolve_local_hostnames', 'mdns_lookup',
	'force_aaaa_soa', 'force_https_soa', 'ui', 'pc_enabled',
	'rules_enabled', 'rules_force_aaaa_soa', 'rules_force_https_soa',
	'use_internal_rules', 'cloudflare_enabled', 'enable_audit_log'
];

const SCALARS = [
	'server_mode', 'port', 'speed_check_mode', 'response_mode', 'cache_size',
	'cache_file', 'rr_ttl', 'rr_ttl_min', 'rr_ttl_max', 'ui_port', 'ui_data_dir',
	'ui_log_max_age', 'ad_block_file', 'pc_client_addr_file', 'pc_block_file',
	'rules_domain_file', 'rules_speed_check_mode', 'rules_ipset_name',
	'rules_nftset_name', 'tproxy_server_port', 'cloudflare_cdn_ip_file',
	'log_level', 'log_output_mode', 'log_size', 'log_num', 'log_file',
	'audit_log_output_mode', 'audit_log_size', 'audit_log_num', 'audit_log_file',
	'custom_conf'
];

const LISTS = [
	'servers', 'pc_client_addr', 'pc_servers', 'rules_servers',
	'cloudflare_ip_alias'
];

const DEFAULTS = {
	enabled: '0',
	server_mode: 'main',
	port: '6053',
	speed_check_mode: 'tcp-syn:443,tcp-syn:80,ping',
	response_mode: 'first-ping',
	dualstack_ip_selection: '1',
	prefetch_domain: '1',
	serve_expired: '1',
	cache_size: '8000',
	cache_persist: '1',
	cache_file: `${BASE_DIR}/smartdns.cache`,
	rr_ttl_min: '600',
	resolve_local_hostnames: '1',
	mdns_lookup: '1',
	force_aaaa_soa: '0',
	force_https_soa: '1',
	ui: '0',
	ui_port: '6080',
	ui_data_dir: '/var/lib/smartdns-lite',
	ui_log_max_age: '30',
	pc_enabled: '0',
	rules_enabled: '0',
	rules_force_aaaa_soa: '0',
	rules_force_https_soa: '1',
	use_internal_rules: '0',
	cloudflare_enabled: '0',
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

const UPLOADS = {
	ad_block_file: { field: 'ad_block_file_upload', dir: DOMAIN_DIR },
	pc_client_addr_file: { field: 'pc_client_addr_file_upload', dir: IP_DIR },
	pc_block_file: { field: 'pc_block_file_upload', dir: DOMAIN_DIR },
	rules_domain_file: { field: 'rules_domain_file_upload', dir: DOMAIN_DIR },
	cloudflare_cdn_ip_file: { field: 'cloudflare_cdn_ip_file_upload', dir: IP_DIR }
};

function T(msgid) {
	return translate(msgid) ?? msgid;
}

function first_section(config, type) {
	let sid;

	try {
		uci.foreach(config, type, s => {
			if (sid == null)
				sid = s['.name'];
		});
	}
	catch {
		sid = null;
	}

	return sid;
}

function get(key, fallback) {
	const value = uci.get(CONF, SECTION, key);

	return value == null ? fallback : value;
}

function as_list(value) {
	let result = [];

	if (value == null)
		return result;

	if (type(value) == 'array') {
		for (let item in value) {
			item = `${item}`;

			if (trim(item) != '')
				push(result, item);
		}
	}
	else {
		const item = trim(`${value}`);

		if (item != '')
			push(result, item);
	}

	return result;
}

function load_values() {
	let values = {};

	for (let key in FLAGS)
		values[key] = `${get(key, DEFAULTS[key] ?? '0')}` == '1' ? '1' : '0';

	for (let key in SCALARS)
		values[key] = `${get(key, DEFAULTS[key] ?? '')}`;

	for (let key in LISTS)
		values[key] = as_list(uci.get(CONF, SECTION, key));

	values.custom_conf = readfile(CUSTOM_CONF) ?? '';

	return values;
}

function collect_form(http) {
	let form = {};

	for (let key in FLAGS)
		form[key] = http.formvalue(key) == '1' ? '1' : '0';

	for (let key in SCALARS) {
		const value = http.formvalue(key);

		form[key] = value == null ? '' : `${value}`;
	}

	for (let key in LISTS)
		form[key] = as_list(http.formvalue(`${key}[]`));

	return form;
}

function valid_uint(value) {
	return match(`${value}`, /^[0-9]+$/);
}

function valid_port(value) {
	if (!valid_uint(value))
		return false;

	const port = int(value);

	return port >= 1 && port <= 65535;
}

function valid_server(value) {
	return match(value, /^(https?|udp|tcp|tls|quic|h3):\/\/[0-9a-zA-Z.\[\]:]+(\/[^\s]*)?(\s+-\S+)*$/);
}

function valid_client(value) {
	if (match(value, /^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(\/([0-9]|[1-2][0-9]|3[0-2]))?$/))
		return true;

	if (match(value, /^([a-fA-F0-9]*:){1,7}[a-fA-F0-9]*(\/([0-9]|[1-9][0-9]|1[0-1][0-9]|12[0-8]))?$/))
		return true;

	return match(value, /^([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})$/);
}

function valid_speed_check(value) {
	if (value == '' || value == 'none')
		return true;

	for (let mode in split(value, ',')) {
		if (mode == 'ping')
			continue;

		if (index(mode, 'tcp:') == 0) {
			if (substr(mode, 4) == '')
				return false;

			continue;
		}

		if (index(mode, 'tcp-syn:') == 0) {
			if (substr(mode, 8) == '')
				return false;

			continue;
		}

		return false;
	}

	return true;
}

function validate(form) {
	let errors = {};

	function add(key, message) {
		if (!errors[key])
			errors[key] = message;
	}

	for (let key in ['servers', 'pc_servers', 'rules_servers']) {
		for (let server in form[key])
			if (!valid_server(server))
				add(key, sprintf(T('Invalid server address: %s'), server));
	}

	for (let client in form.pc_client_addr)
		if (!valid_client(client))
			add('pc_client_addr', T('Client address format error, please input IP address or MAC address.'));

	for (let alias in form.cloudflare_ip_alias)
		if (!match(alias, /^[0-9a-fA-F:.]+$/))
			add('cloudflare_ip_alias', T('IP alias must be a valid IP address.'));

	if (!valid_uint(form.cache_size))
		add('cache_size', T('Cache size must be a non-negative integer.'));

	for (let key in ['rr_ttl', 'rr_ttl_min', 'rr_ttl_max'])
		if (form[key] != '' && !valid_uint(form[key]))
			add(key, T('TTL must be a non-negative integer.'));

	for (let key in ['ui_log_max_age', 'log_num', 'audit_log_num'])
		if (form[key] != '' && !valid_uint(form[key]))
			add(key, T('Value must be a non-negative integer.'));

	if (form.server_mode != 'main' && !valid_port(form.port))
		add('port', T('DNS server port must be between 1 and 65535.'));

	if (form.ui == '1' && !valid_port(form.ui_port))
		add('ui_port', T('WebUI port must be between 1 and 65535.'));

	if (form.use_internal_rules == '1' && !valid_port(form.tproxy_server_port))
		add('tproxy_server_port', T('A TPROXY server port is required when using internal IP rules.'));

	if (form.pc_enabled == '1' && form.server_mode != 'main')
		add('pc_enabled', T('Parental control feature is only available in Main DNS mode.'));

	if (!valid_speed_check(form.speed_check_mode))
		add('speed_check_mode', T('Speed check mode is invalid.'));

	if (!valid_speed_check(form.rules_speed_check_mode))
		add('rules_speed_check_mode', T('Speed check mode is invalid.'));

	if (form.use_internal_rules == '0') {
		for (let ipset in split(form.rules_ipset_name, ','))
			if (ipset != '' && !match(ipset, /^(#[4|6]:)?[a-zA-Z0-9\-_]+$/))
				add('rules_ipset_name', T('ipset name format error, format: [#[4|6]:]ipsetname'));

		for (let nftset in split(form.rules_nftset_name, ','))
			if (nftset != '' && !match(nftset, /^#[4|6]:[a-zA-Z0-9\-_]+#[a-zA-Z0-9\-_]+#[a-zA-Z0-9\-_]+$/))
				add('rules_nftset_name', T('NFTset name format error, format: [#[4|6]:[family#table#set]]'));
	}

	return errors;
}

function ensure_dirs() {
	if (!stat(BASE_DIR))
		mkdir(BASE_DIR, 0o755);

	if (!stat(DOMAIN_DIR))
		mkdir(DOMAIN_DIR, 0o755);

	if (!stat(IP_DIR))
		mkdir(IP_DIR, 0o755);
}

function store(form) {
	ensure_dirs();

	if (!uci.get(CONF, SECTION))
		uci.set(CONF, SECTION, SECTION);

	for (let key in FLAGS)
		uci.set(CONF, SECTION, key, form[key]);

	for (let key in SCALARS) {
		if (key == 'custom_conf')
			continue;

		if (form[key] == '')
			uci.delete(CONF, SECTION, key);
		else
			uci.set(CONF, SECTION, key, form[key]);
	}

	for (let key in LISTS) {
		if (length(form[key]) == 0)
			uci.delete(CONF, SECTION, key);
		else
			uci.set(CONF, SECTION, key, form[key]);
	}

	uci.commit(CONF);

	const custom = replace(trim(form.custom_conf ?? ''), /\r\n/g, '\n');

	writefile(CUSTOM_CONF, custom == '' ? '' : `${custom}\n`);
}

function service_status(http) {
	let running = false;

	try {
		const result = ubus.call('service', 'list', { name: CONF });

		running = !!(result?.[CONF]?.instances?.[CONF]?.running);
	}
	catch {
		running = false;
	}

	const server_mode = `${get('server_mode', 'main')}`;
	const port = `${get('port', '6053')}`;
	const dnsmasq_sid = first_section('dhcp', 'dnsmasq');
	const dnsmasq_servers = dnsmasq_sid ? uci.get('dhcp', dnsmasq_sid, 'server') : null;
	const dnsmasq_server = type(dnsmasq_servers) == 'array'
		? join(' ', dnsmasq_servers)
		: `${dnsmasq_servers ?? ''}`;
	const ui_port = `${get('ui_port', '6080')}`;
	const host = replace(`${http.getenv('HTTP_HOST') ?? http.getenv('SERVER_NAME') ?? 'localhost'}`, /:\d+$/, '');
	const scheme = (http.getenv('HTTPS') == 'on' || http.getenv('HTTPS') == '1') ? 'https' : 'http';

	return {
		running,
		enabled: `${get('enabled', '0')}`,
		server_mode,
		port,
		ui_enable: `${get('ui', '0')}`,
		has_ui: stat(UI_PLUGIN)?.type == 'file',
		ui_url: `${scheme}://${host}:${ui_port}`,
		forward_failure: server_mode == 'dnsmasq_upstream' && port != '53' &&
			index(dnsmasq_server, `127.0.0.1#${port}`) < 0
	};
}

function notice(http) {
	if (http.formvalue('saved') == '1')
		return T('Settings saved successfully.');

	if (http.formvalue('restarted') == '1')
		return T('Service restarted.');

	return null;
}

return {
	index: function() {
		include('smartdns-lite/index', {
			form: load_values(),
			errors: {},
			notice: notice(http),
			has_ui: stat(UI_PLUGIN)?.type == 'file'
		});
	},

	save: function() {
		let pending = {};

		ensure_dirs();

		http.setfilehandler(function(meta, chunk, eof) {
			const cfg = UPLOADS[meta?.name];

			if (!cfg || !meta?.file)
				return;

			const filename = basename(`${meta.file}`);

			if (!match(filename, /^[A-Za-z0-9._-]+$/) || filename == '.' || filename == '..') {
				pending[meta.name] = { error: T('Invalid file name') };
				return;
			}

			const target = `${cfg.dir}/${filename}`;

			if (!pending[meta.name]) {
				const fd = open(target, 'w', 0o644);

				if (!fd) {
					pending[meta.name] = { error: T('Unable to store uploaded file') };
					return;
				}

				pending[meta.name] = { target, fd };
			}

			if (chunk != null && length(chunk) > 0)
				pending[meta.name].fd.write(chunk);

			if (eof)
				pending[meta.name].fd.close();
		});

		const form = collect_form(http);
		const errors = validate(form);

		for (let key in UPLOADS) {
			if (!pending[key])
				continue;

			if (pending[key].error)
				errors[key] = pending[key].error;
			else
				form[key] = pending[key].target;
		}

		if (length(keys(errors)) > 0) {
			include('smartdns-lite/index', {
				form,
				errors,
				notice: null,
				has_ui: stat(UI_PLUGIN)?.type == 'file'
			});
			return;
		}

		store(form);
		system(`${INIT_SCRIPT} restart >/dev/null 2>&1`);
		http.redirect(`${dispatcher.build_url('admin/services/smartdns-lite')}?saved=1`);
	},

	status: function() {
		http.prepare_content('text/html; charset=UTF-8');
		include('smartdns-lite/status', { status: service_status(http) });
	},

	restart: function() {
		system(`${INIT_SCRIPT} restart >/dev/null 2>&1`);
		http.redirect(`${dispatcher.build_url('admin/services/smartdns-lite')}?restarted=1`);
	}
};
