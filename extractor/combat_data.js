// Static projection of guarded writes from the audited ABC. Never run an AVM or export AS3.
function exportCombatWrites(abc) {
    var pool = abc.constants, methods = {}, root;
    function local(id) { return String(pool.getString(pool.getMultiname(id).name_index)); }
    for (var i = 0; i < abc.instance_info.size(); ++i) {
        var instance = abc.instance_info.get(i);
        if (local(instance.name_index) !== 'MainTimeline') continue;
        if (root) throw Error('Ambiguous combat timeline');
        root = instance;
    }
    if (!root) throw Error('Missing combat timeline');
    for (var i = 0; i < root.instance_traits.traits.size(); ++i) {
        var t = root.instance_traits.traits.get(i);
        if (t.kindType === 1) methods[local(t.name_index)] = t.method_info;
    }
    var selectors = /^(chp|chapterpart|stagepart|battlemode|battlepick|wave|towerset|towerpick|bossdifficulty|firsttimestage)$/;
    function writes(method, fields, extra) {
        if (!(method in methods)) throw Error('Missing combat method: ' + method);
        var code = abc.findBody(methods[method]).getCode(), ins = code.code;
        var ops = [], args = [], names = [], targets = [], result = [], guards = [];
        for (var p = 0; p < ins.size(); ++p) {
            var x = ins.get(p), op = String(x.definition.instructionName);
            ops.push(op);
            args.push(x.operands ? Number(x.operands[0]) : null);
            if (/^(getproperty|getlex|callproperty|initproperty|setproperty)$/.test(op)) names[p] = local(args[p]);
            if (/^(ifne|ifnle|iftrue|iffalse|jump)$/.test(op)) targets[p] = Number(code.adr2pos(x.getTargetAddress()));
        }
        function literal(p) {
            var op = ops[p], a = args[p];
            if (op === 'pushstring') return String(pool.getString(a));
            if (op === 'pushdouble') return Number(pool.getDouble(a));
            if (op === 'pushint') return Number(pool.getInt(a));
            if (op === 'pushuint') return Number(pool.getUInt(a));
            if (op === 'pushbyte' || op === 'pushshort') return a;
            throw Error('Expected combat literal in ' + method);
        }
        function sequence(p, pattern) { return ops.slice(p, p+pattern.length).join(' ') === pattern.join(' '); }
        function comparison(p) {
            if (ops[p-3] === 'getlocal0' && ops[p-2] === 'getproperty' && selectors.test(names[p-2]) &&
                    /^(pushbyte|pushshort)$/.test(ops[p-1])) return [names[p-2], args[p-1], p-3];
            if (extra && sequence(p-6,['getlocal0','pushstring','getlocal1','add','getproperty','pushbyte']) &&
                    literal(p-5) === 'enemy') return ['enemy_id',args[p-1],p-6];
            return null;
        }
        var branches = [];
        for (var p = 0; p < ops.length; ++p) {
            guards = guards.filter(function(g) { return g.end > p; });
            var op = ops[p], test = null, values = [];
            if (op === 'ifne') test = comparison(p);
            if (extra && op === 'ifnle' && (test = comparison(p))) {
                for (var j=1; j<test[1]; ++j) values.push(j);
            }
            if (extra && op === 'iffalse' && ops[p-1] === 'lessequals' && ops[p-5] === 'pop' &&
                    ops[p-6] === 'iffalse' && targets[p-6] === p && ops[p-8] === 'greaterequals') {
                test = comparison(p-1);
                var lo = comparison(p-8);
                if (test && lo && lo[0] === test[0]) for (var j=lo[1]; j<test[1]; ++j) values.push(j);
                else test = null;
            }
            // A short-circuit OR of equalities joins at the next dup (or final iffalse).
            if (op === 'iffalse' && ops[p-1] === 'equals') {
                var q = p-1;
                test = comparison(q);
                var start = test && test[2];
                while (test && ops[start-1] === 'pop' && ops[start-2] === 'iftrue' && targets[start-2] === q+1 &&
                        ops[start-3] === 'dup' && ops[start-4] === 'equals') {
                    q = start-4;
                    var prev = comparison(q);
                    if (!prev || prev[0] !== test[0]) { test = null; break; }
                    values.unshift(prev[1]);
                    start = prev[2];
                }
            }
            if (test && targets[p] > p) {
                var ids = values.concat([test[1]]), end = targets[p];
                guards.push({key:test[0], ids:ids, start:p+1, end:end});
                if (extra && ops[end-1] === 'jump' && targets[end-1] > end)
                    branches.push({key:'!'+test[0],ids:ids,start:end,end:targets[end-1]});
            }
            if (op !== 'initproperty' && op !== 'setproperty') continue;
            var field = names[p], rhs = ops[p-1], value, dynamic = false;
            if (extra && field === 'null' && op === 'setproperty') {
                var len = rhs === 'add' ? 6 : 1, left = p-len-4;
                if (!sequence(left,['getlocal0','pushstring','getlocal1','add'])) continue;
                field = literal(left+1); dynamic = true;
            }
            if (!fields.test(field)) continue;
            var ctx = {};
            guards.forEach(function(g) { ctx[g.key] = g.ids; });
            if (method === 'enemysetup' && !extra) {
                var mode = (ctx.battlemode || [])[0];
                if (mode !== 1 && mode !== 3 && mode !== 4) continue;
                if (/^boss/.test(names[p]) ? mode !== 4 : mode === 4) continue;
                if (names[p] === 'bgbattle' && mode !== 1) continue;
            }
            if (extra) {
                branches.forEach(function(g){if(g.start<=p && p<g.end) ctx[g.key]=(ctx[g.key]||[]).concat(g.ids);});
                if (method === 'enemysetup' && !ctx.battlemode && !ctx.enemy_id) continue;
                if (dynamic && !ctx.enemy_id) continue;
                if (field === 'bosscard' && !ctx.enemy_id) continue;
                if (ctx.enemy_id && ctx.enemy_id[0] === 0) continue;
                if ((/^enemy[1-5]$|^rndene|^boss(de)?buff|^bossattack/.test(field)) && String(ctx.battlemode) !== '2') continue;
            }
            if ((dynamic || ops[p-2] === 'getlocal0') && /^(pushbyte|pushshort|pushint|pushuint|pushdouble|pushstring)$/.test(rhs)) {
                value = literal(p-1);
            } else if (dynamic && sequence(p-4,['getlocal0','getproperty','multiply','add']) && names[p-3]==='enemylvl') {
                value = [literal(p-6),literal(p-5)];
            } else if (extra && field==='stagelevel' && sequence(p-9,['getlocal0','pushstring','getlocal0','getproperty','add','getproperty','pushbyte','multiply','add']) &&
                    literal(p-8)==='towerstage' && names[p-6]==='towerpick') {
                value = [literal(p-10),literal(p-3)];
            } else if (extra && /^rndene/.test(field) && names[p-1]==='int') {
                var high = ops[p-3] === 'pushbyte', e = high ? p-4 : p-2;
                if (ops[e]!=='add' || names[e-1]!=='battleaddnum' || names[e-3]!=='floor' || ops[e-4]!=='multiply' || names[e-6]!=='random')
                    throw Error('Unrecognized tower draw');
                value = [high ? literal(p-3) : 0,literal(e-5)];
            } else if (extra && rhs==='add' && names[p-2]==='battlepick' && ops[p-3]==='getlocal0') {
                value = {add_pick:literal(p-4)};
            } else if ((rhs === 'getproperty' && ops[p-2] === 'getlocal0' && ops[p-3] === 'getlocal0') ||
                       (rhs === 'getlex' && ops[p-2] === 'getlocal0')) {
                value = {read:names[p-1], lexical:rhs === 'getlex'};
            } else throw Error('Unrecognized combat assignment: ' + method + '.' + field);
            result.push([ctx, field, value]);
        }
        return result;
    }
    var doc = {
        cards:writes('pickthestage', /^(stagelevel|stagewaves|bxp)$/),
        encounters:writes('enemysetup', /^(bgbattle|enemy[1-5]|bossattack[1-4]|boss(de)?buff(atk|def|critrate|critdmg))$/),
        bosses:writes('bossdetails', /^(bossname|bossnum|bossele)$/),
        units:writes('frame6', /^u(name|element|skill|passive|hp|atk|def)x[1-9][0-9]*$/),
        auxiliary:writes('enemysetup', /^(bgbattle|drop(gemschance|goldchance|goldamount|chest(chance|type)[1-3])|battleaddnum|enemy[1-5]|rndenex?[1-5]|bossattack[1-4]|boss(de)?buff(atk|def|critrate|critdmg)|enenname|eele|ene(hp|atk|def|crit|critdmg|atkbuff)|bosscard)$/, true),
        defaultArena:writes('frame84', /^bgbattle$/),
        towerCard:writes('picktowerstage', /^(stagelevel|stagewaves)$/, true),
        towerXp:writes('starttowerpick', /^bxp$/, true),
        trainingCard:writes('picktrainingstage', /^(stagelevel|stagewaves|bxp)$/, true),
        shadowXp:writes('frame47', /^bxp$/),
        shadowLevel:writes('shadowpage', /^stagelevel$/, true),
        shadowStats:writes('bossdetails', /^start(maxhp|atk|atkbuff|defbuff|critbuff|critdmgbuff)$/, true),
        bonus:writes('resultsupdate', /^bonusgems$/, true)
    };
    java.lang.System.out.write(new java.lang.String(JSON.stringify(doc)).getBytes('UTF-8'));
    java.lang.System.out.flush();
}
