// Select numeric operands from the initializer and the two progression classes, not UI strings.
function exportUnitsData(abc) {
    var cp = abc.constants, panel = 'enhancescreen_11446', main = 'MainTimeline';
    var methods = {}, defaults = {}, levels = {}, prices = {sk:{}, pa:{}, awaken:{}},
        caps = [], awakenXp = {}, gains = {}, gold, batch;
    function name(id) { return String(cp.getString(cp.getMultiname(id).name_index)); }
    function put(map, key, value) {
        if (key in map) throw Error('units_data: duplicate assignment ' + key);
        map[key] = value;
    }
    [main, panel].forEach(function(owner) {
        var wanted = owner === main ? ['frame5','updatelevel'] : ['updateall','enhanceupdate','enhancego','awakengo','enhbt1x','enhbt2x','enhbt3x'];
        for (var i=0; i<abc.instance_info.size(); ++i) {
            var c=abc.instance_info.get(i);
            if (name(c.name_index) !== owner) continue;
            var ts=c.instance_traits.traits;
            for (var j=0; j<ts.size(); ++j) {
                var t=ts.get(j), key=name(t.name_index);
                if (t.kindType === 1 && wanted.indexOf(key) >= 0) put(methods,key,t.method_info);
            }
        }
        wanted.forEach(function(key) { if (!(key in methods)) throw Error('units_data: missing ' + key); });
    });
    Object.keys(methods).forEach(function(method) {
        var body=abc.findBody(methods[method]).getCode(), ops=body.code, row, rank, end=-1, level, tier;
        function op(p) { return p<0 || p>=ops.size() ? '' : String(ops.get(p).definition.instructionName); }
        function arg(p) { return Number(ops.get(p).operands[0]); }
        function str(p) { return op(p)==='pushstring' ? String(cp.getString(arg(p))) : ''; }
        function field(p,k) { return op(p)===k ? name(arg(p)) : ''; }
        function lit(p) {
            if (op(p)==='pushint') return Number(cp.getInt(arg(p)));
            if (op(p)==='pushuint') return Number(cp.getUInt(arg(p)));
            if (/^push(byte|short)$/.test(op(p))) return arg(p);
            throw Error('units_data: expected integer in ' + method);
        }
        for (var p=0; p<ops.size(); ++p) {
            var k=op(p), f=field(p,'initproperty'), s=str(p-4);
            if (method==='frame5') {
                if (/^(if|jump|lookupswitch)/.test(k)) break; // The saved-game reader follows the defaults.
                if (/^(?:c|p|sk|pa|xp)\d+$|^(unit|pet)\d+x\d+$|^(party|petparty)$/.test(f)) put(defaults,f,lit(p-1));
            } else if (method==='updatelevel' && k==='setproperty' && op(p-3)==='getlocal1' && op(p-2)==='add') {
                if (s==='ulevel') { level=lit(p-1); put(levels,level,{}); }
                if (s==='xphigh' || s==='xpneed') put(levels[level],s,lit(p-1));
            } else if (method==='updateall') {
                if (p>=end) row=null;
                if (k==='ifne' && /^(sk|pa)$/.test(str(p-6)) && field(p-4,'getproperty')==='currentchar') {
                    rank=lit(p-1); row={}; put(prices[str(p-6)],rank,row); end=Number(body.adr2pos(ops.get(p).getTargetAddress()));
                }
                if (f==='maxlevel') { row={}; put(prices.awaken,lit(p-1),row); end=ops.size(); }
                var m=/^need(ski|awa)(1|2|3|gold)$/.exec(f);
                if (m) { if (!row) throw Error('units_data: unguarded price'); put(row,m[2],lit(p-1)); }
            } else if (method==='enhanceupdate') {
                if (k==='ifne' && field(p-2,'getproperty')==='enhpick') tier=lit(p-1);
                if (f==='enhgainexp' || f==='enhgoldneed') {
                    if (op(p-1)!=='add' || field(p-3,'getproperty')!==f) throw Error('units_data: invalid increment');
                    if (f==='enhgainexp') put(gains,tier,lit(p-2)); else gold=lit(p-2);
                }
            } else if (/^enhbt[123]x$/.test(method) && k==='ifnlt' && field(p-2,'getproperty')==='enhtotal') {
                if (batch!==undefined && batch!==lit(p-1)) throw Error('units_data: inconsistent batch limit');
                batch=lit(p-1);
            } else if (method==='awakengo' || method==='enhancego') {
                if (k==='ifne' && str(p-6)==='ulevel') level=lit(p-1);
                if (k==='setproperty' && str(p-5)==='xp' && field(p-3,'getproperty')==='currentchar') {
                    if (method==='awakengo') put(awakenXp,level,lit(p-1)); else caps.push(lit(p-1));
                }
            }
        }
    });
    java.lang.System.out.write(new java.lang.String(JSON.stringify({defaults:defaults,levels:levels,prices:prices,
        caps:caps,awakenXp:awakenXp,gains:gains,gold:gold,batch:batch})).getBytes('UTF-8'));
    java.lang.System.out.flush();
}
