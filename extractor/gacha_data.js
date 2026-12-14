// Read literal bounds and guarded assignments, never run the movie or export source text.
function exportGachaData(abc) {
    var cp = abc.constants, methods = {}, widths = {}, starts = {}, overflow = {}, offers = {}, pages = {}, rolls = {};
    function name(id) { return String(cp.getString(cp.getMultiname(id).name_index)); }
    function put(map, key, value) {
        if (key in map) throw Error('Duplicate Gacha assignment: ' + key);
        map[key] = value;
    }
    for (var i=0; i<abc.instance_info.size(); ++i) {
        var c = abc.instance_info.get(i);
        if (name(c.name_index) !== 'MainTimeline') continue;
        for (var j=0; j<c.instance_traits.traits.size(); ++j) {
            var t = c.instance_traits.traits.get(j);
            if (t.kindType === 1) put(methods, name(t.name_index), t.method_info);
        }
    }
    ['frame11','frame65','switchgachachar','gpull1','gpull2','gpull3','gpull4'].forEach(function(method) {
        if (!(method in methods)) throw Error('Missing Gacha method: ' + method);
        var body = abc.findBody(methods[method]).getCode(), ins = body.code;
        function op(p) { return p<0 || p>=ins.size() ? '' : String(ins.get(p).definition.instructionName); }
        function arg(p) { return Number(ins.get(p).operands[0]); }
        function field(p) { return name(arg(p)); }
        function literal(p) {
            if (op(p) === 'pushint') return Number(cp.getInt(arg(p)));
            if (op(p) === 'pushuint') return Number(cp.getUInt(arg(p)));
            if (!/^(pushbyte|pushshort)$/.test(op(p))) throw Error('Expected Gacha integer in ' + method);
            return arg(p);
        }
        var guard = null, end = -1, bounds = [], denominator;
        for (var p=0; p<ins.size(); ++p) {
            var kind = op(p);
            if (p >= end) guard = null;
            if (kind === 'ifne' && op(p-2) === 'getproperty' &&
                    ((method === 'frame65' && field(p-2) === 'gachaselect') ||
                     (method === 'switchgachachar' && field(p-2) === 'gachapage'))) {
                guard = {}; end = Number(body.adr2pos(ins.get(p).getTargetAddress()));
                put(method === 'frame65' ? offers : pages, literal(p-1), guard);
            }
            if (kind === 'initproperty' || kind === 'setproperty') {
                var f = field(p);
                if ((method === 'frame11' && /^maxgacha/.test(f)) || (method === 'frame65' && /^maxl?pet$/.test(f)))
                    put(widths, f, literal(p-1));
                if (method === 'frame65' && /^gachagold[123]$/.test(f)) put(overflow, f, literal(p-1));
                if (guard && /^(featurednum|fc[1-5]|gachagopulls)$/.test(f)) put(guard, f, literal(p-1));
                if (guard && /^o[1235]$/.test(f)) {
                    var unary = op(p-1) === 'decrement';
                    var prev = unary ? p-2 : p-3;
                    if (op(prev) !== 'getproperty' || field(prev) !== f ||
                            (!unary && op(p-1) !== (f === 'o5' ? 'add' : 'subtract')))
                        throw Error('Incompatible Gacha balance assignment: ' + f);
                    put(guard, f, unary ? 1 : literal(p-2));
                }
            }
            if (method.indexOf('gpull') !== 0) continue;
            if (/^(ifnle|ifnge|greaterequals|lessequals)$/.test(kind) && op(p-5) === 'pushstring' &&
                    String(cp.getString(arg(p-5))) === 'g' && op(p-4) === 'getlocal1' && op(p-3) === 'add' && op(p-2) === 'getproperty')
                bounds.push([kind === 'ifnle' ? 'first' : kind === 'lessequals' ? 'hi' : 'lo', literal(p-1)]);
            if (kind === 'callproperty' && field(p) === 'random') {
                if (op(p+1) === 'getlocal0' && op(p+2) === 'getproperty' && op(p+3) === 'multiply' &&
                        op(p+4) === 'callproperty' && field(p+4) === 'floor' && op(p+6) === 'add') {
                    var key = field(p+2), first = literal(p+5);
                    if (key in starts && starts[key] !== first) throw Error('Inconsistent Gacha bank origin: ' + key);
                    starts[key] = first;
                } else if (op(p-5) === 'getlocal1' && op(p-6) === 'pushstring' && String(cp.getString(arg(p-6))) === 'g') {
                    denominator = literal(p+1);
                }
            }
        }
        if (method.indexOf('gpull') === 0) rolls[method] = {denominator:denominator, bounds:bounds};
    });
    java.lang.System.out.write(new java.lang.String(JSON.stringify({widths:widths,starts:starts,overflow:overflow,
        offers:offers,pages:pages,rolls:rolls})).getBytes('UTF-8'));
    java.lang.System.out.flush();
}
