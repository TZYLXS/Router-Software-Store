'use strict';
'require view';
'require form';
'require uci';
'require rpc';
'require ui';

var callCatalog = rpc.declare({ object: 'router_store', method: 'catalog', expect: {} });

var DEFAULT_REPO = 'https://raw.githubusercontent.com/TZYLXS/Router-Software-Store/main';
var DEFAULT_ICON = '/luci-static/resources/router_store/icon-default.png';

function trimRepo(u) {
	return String(u || DEFAULT_REPO).trim().replace(/\/+$/, '');
}

function appIconUrl(repo, app) {
	if (app.icon_url) {
		if (/^https?:\/\//i.test(app.icon_url))
			return app.icon_url;
		return repo + '/' + String(app.icon_url).replace(/^\/+/, '');
	}
	return repo + '/softcenter/res/icon-' + encodeURIComponent(app.name) + '.png';
}

function appPackageUrl(repo, app) {
	var rel = app.tar_url || (app.name + '/' + app.name + '.tar.gz');
	if (/^https?:\/\//i.test(rel))
		return rel;
	return repo + '/' + String(rel).replace(/^\/+/, '');
}

function extraPackageLinks(repo, app) {
	var links = [];
	var candidates = [];
	if (app.openwrt && app.openwrt.url)
		candidates.push({ label: _('下载 OpenWRT 包'), url: app.openwrt.url });
	if (app.ipk_url)
		candidates.push({ label: _('下载 IPK'), url: app.ipk_url });
	if (app.apk_url)
		candidates.push({ label: _('下载 APK'), url: app.apk_url });
	candidates.forEach(function(c) {
		var href = /^https?:\/\//i.test(c.url) ? c.url : repo + '/' + String(c.url).replace(/^\/+/, '');
		links.push(E('a', {
			'class': 'btn cbi-button cbi-button-action',
			'href': href,
			'target': '_blank',
			'rel': 'noopener noreferrer',
			'style': 'margin-right:6px;margin-top:6px;display:inline-block'
		}, c.label));
	});
	return links;
}

function renderApp(repo, app) {
	var desc = app.description || app.desc || _('暂无描述');
	var icon = E('img', {
		'src': appIconUrl(repo, app),
		'width': 60,
		'height': 60,
		'style': 'width:60px;height:60px;border-radius:10px;object-fit:contain;background:#f4f6f8;flex:0 0 auto',
		'referrerpolicy': 'no-referrer',
		'alt': app.title || app.name || ''
	});
	icon.onerror = function() {
		this.onerror = null;
		this.src = DEFAULT_ICON;
	};

	var links = [
		E('a', {
			'class': 'btn cbi-button cbi-button-apply',
			'href': appPackageUrl(repo, app),
			'target': '_blank',
			'rel': 'noopener noreferrer',
			'style': 'margin-right:6px;margin-top:6px;display:inline-block'
		}, _('下载资源包'))
	].concat(extraPackageLinks(repo, app));

	return E('div', {
		'style': 'display:flex;gap:12px;padding:12px;border:1px solid #e3e7ec;border-radius:10px;background:#fff;min-width:280px;flex:1 1 300px;box-sizing:border-box'
	}, [
		icon,
		E('div', { 'style': 'min-width:0;flex:1' }, [
			E('div', { 'style': 'display:flex;align-items:center;gap:8px;flex-wrap:wrap' }, [
				E('strong', { 'style': 'font-size:15px' }, app.title || app.name || ''),
				app.version ? E('span', {
					'style': 'font-size:12px;color:#1565c0;background:#e8f2ff;border-radius:999px;padding:1px 8px'
				}, 'v' + app.version) : ''
			]),
			E('div', { 'style': 'margin-top:4px;font-size:12px;color:#666;line-height:1.5;word-break:break-word' }, desc),
			E('div', { 'style': 'margin-top:4px;font-size:11px;color:#999' }, app.name || ''),
			E('div', { 'style': 'margin-top:4px' }, links)
		])
	]);
}

return view.extend({
	load: function() {
		return Promise.all([
			uci.load('router_store'),
			L.resolveDefault(callCatalog(), { ok: false, error: 'RPC 无响应，请检查 rpcd 服务' })
		]);
	},

	renderCatalog: function(res, repo) {
		if (!res || res.ok === false)
			return E('div', {
				'style': 'padding:12px;border:1px solid #f0b8b8;border-radius:8px;background:#fff5f5;color:#b71c1c;margin-bottom:12px'
			}, _('目录加载失败：') + ((res && res.error) || _('未知错误')));

		var apps = res.apps || [];
		if (Array.isArray(res)) apps = res;
		if (!apps.length)
			return E('div', { 'class': 'cbi-section-descr' }, _('仓库目录中没有插件。'));

		return E('div', {}, [
			E('div', { 'style': 'margin-bottom:10px;font-size:13px;color:#555' }, [
				_('应用数量：'),
				E('strong', {}, String(apps.length)),
				res.version ? ' · ' + _('目录版本：') + res.version : ''
			]),
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:12px' }, apps.map(function(app) {
				return renderApp(repo, app);
			}))
		]);
	},

	render: function(data) {
		var repo = trimRepo(uci.get('router_store', 'main', 'repo_url'));
		var res = data[1] || {};

		var header = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, _('Router软件商店（OpenWRT / QWRT）')),
			E('div', { 'class': 'cbi-section-descr', 'style': 'line-height:1.7' }, [
				_('读取与梅林软件中心相同的商店资产（softcenter/app.json.js 与 softcenter/res/icon-*.png），默认 GitHub 仓库，也可以在下方指向任意自建静态仓库。'),
				E('br'),
				_('当前仓库：'),
				E('a', { 'href': repo, 'target': '_blank', 'rel': 'noopener noreferrer' }, repo)
			]),
			E('div', { 'style': 'margin-top:8px;display:flex;gap:8px;flex-wrap:wrap' }, [
				E('button', {
					'class': 'btn cbi-button cbi-button-action',
					'click': function() { location.reload(); }
				}, _('刷新目录')),
				E('a', {
					'class': 'btn cbi-button',
					'href': repo,
					'target': '_blank',
					'rel': 'noopener noreferrer'
				}, _('打开仓库'))
			])
		]);

		var catalogView = this.renderCatalog(res, repo);

		var m = new form.Map('router_store', _('仓库设置'),
			_('仓库地址填写 raw 基址，例如 GitHub raw、Gitee raw 或自建静态仓库；程序会请求 <仓库>/softcenter/app.json.js，并加载 <仓库>/softcenter/res/icon-<name>.png。'));
		var s = m.section(form.NamedSection, 'main', 'store', _('自定义仓库'));
		s.anonymous = false;

		var o = s.option(form.Value, 'repo_url', _('仓库地址'));
		o.default = DEFAULT_REPO;
		o.placeholder = DEFAULT_REPO;
		o.rmempty = false;
		o.description = _('支持 https:// 或 http://；保存并应用后页面会使用新仓库重新加载目录。');
		o.validate = function(section, value) {
			value = (value || '').trim();
			if (!/^https?:\/\/[^\s'"]+$/i.test(value))
				return _('请输入以 http:// 或 https:// 开头、不含空格的仓库地址');
			return true;
		};

		var formNode = m.render();
		return Promise.resolve(formNode).then(function(node) {
			return E('div', {}, [ header, catalogView, E('hr'), node ]);
		});
	}
});