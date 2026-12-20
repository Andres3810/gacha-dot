// Java 8 Nashorn adapter. FFDec reads the tags; no AVM, URL resolver or GUI.
var SWF = Java.type('com.jpexs.decompiler.flash.SWF');
var Input = Java.type('com.jpexs.decompiler.flash.SWFInputStream');
var Tag = Java.type('com.jpexs.decompiler.flash.tags.Tag');
var Character = Java.type('com.jpexs.decompiler.flash.tags.base.CharacterTag');
var Place = Java.type('com.jpexs.decompiler.flash.tags.base.PlaceObjectTypeTag');
// Nashorn's bean property `name` calls Tag.getName() (a formatted caption).
var labelName = Java.type('com.jpexs.decompiler.flash.tags.FrameLabelTag').class.getField('name');
var Files = Java.type('java.nio.file.Files');
var Paths = Java.type('java.nio.file.Paths');
var source = Paths.get(arguments[0]), output = Paths.get(arguments[1]);
var rootName = String(arguments[2]);
var leavesOnly = arguments[3] === 'leaves', byRootId = arguments[3] === 'roots';
var raster = arguments[3] === 'raster';
var needGeometry = leavesOnly || byRootId || raster;
var swf = new SWF(), stream = Files.newInputStream(source), bytes;
try {
    var signature = stream.read();
    stream.close();
    if (signature === 70) {
        bytes = Files.readAllBytes(source);
    } else {
        stream = Files.newInputStream(source);
        var buffer = new (Java.type('java.io.ByteArrayOutputStream'))();
        if (!SWF.decompress(stream, buffer)) throw Error('FFDec could not decompress the SWF');
        bytes = buffer.toByteArray();
        buffer = null;
    }
} finally { stream.close(); }
var input = new Input(swf, bytes);
var header = SWF.decodeHeader(input.readBytes(8, 'header'));
swf.version = header.version;
if (Number(header.fileSize) !== bytes.length) throw Error('Inconsistent uncompressed SWF size: ' + header.fileSize + ' / ' + bytes.length);
swf.displayRect = input.readRECT('frameSize');
swf.frameRate = input.readFIXED8('frameRate');
swf.frameCount = input.readUI16('frameCount');
var known = Tag.getKnownClasses(), definitions = {}, classes = {}, idsByName = Object.create(null);
function resolve(stub) {
    var t = Input.resolveTag(stub, 0, false, false, true, true);
    if (!t || t.getClass().getSimpleName() == 'TagStub' || t.getClass().getSimpleName() == 'ErrorTag')
        throw Error('FFDec could not resolve tag at ' + stub.getPos());
    return t;
}
if (arguments[3] === 'audio') { exportAudio(arguments[4]); exit(0); }
if (arguments[3] === 'fonts') { exportFonts(arguments[4]); exit(0); }
if (arguments[3] === 'texts') { exportTexts(arguments[4]); exit(0); }
if (arguments[3] === 'arcade_messages') { exportArcadeMessages(arguments[4]); exit(0); }
if (arguments[3] === 'presets') { exportPresetData(); exit(0); }
if (arguments[3] === 'extra_slots') { exportExtraSlots(auditedABC()); exit(0); }
if (arguments[3] === 'combat_data') { load(String(arguments[4])); exportCombatWrites(auditedABC()); exit(0); }
if (arguments[3] === 'gacha_data') { load(String(arguments[4])); exportGachaData(auditedABC()); exit(0); }
if (arguments[3] === 'units_data') { load(String(arguments[4])); exportUnitsData(auditedABC()); exit(0); }
function auditedABC() {
    var result = null;
    while (input.available() > 0) {
        var stub = input.readTag(swf, 0, input.getPos(), false, false, false, true);
        if (stub.getId() === 0) break;
        if (stub.getId() !== 82) continue;
        var abc = resolve(stub).getABC();
        if (abc.constants.getStringCount() !== 38376) continue;
        if (result) throw Error('Ambiguous audited string pool');
        result = abc;
    }
    if (!result) throw Error('Audited string pool not found');
    return result;
}
function auditedStringPool() { return auditedABC().constants; }
function exportExtraSlots(abc) {
    var cp = abc.constants, body = null, rows = [];
    function name(id) { return String(cp.getString(cp.getMultiname(id).name_index)); }
    for (var i=0; i<abc.instance_info.size(); ++i) {
        var owner = abc.instance_info.get(i);
        if (name(owner.name_index) !== 'MainTimeline') continue;
        var traits = owner.instance_traits.traits;
        for (var j=0; j<traits.size(); ++j) {
            var t = traits.get(j);
            if (t.kindType !== 1 || name(t.name_index) !== 'frame5') continue;
            if (body) throw Error('extra_slots: ambiguous initializer');
            body = abc.findBody(t.method_info);
        }
    }
    if (!body) throw Error('extra_slots: missing initializer');
    var ops = body.getCode().code;
    function op(p) { return p < 0 ? '' : String(ops.get(p).definition.instructionName); }
    for (var p=0; p<ops.size(); ++p) {
        var k = op(p);
        if (/^(if|jump|lookupswitch|return|throw)/.test(k)) break;
        if (k !== 'initproperty' && k !== 'setproperty') continue;
        var match = /^(extraname|extraslot)(\d+)$/.exec(name(ops.get(p).operands[0]));
        if (!match) continue;
        if (op(p-2) !== 'getlocal0' || op(p-1) !== 'pushstring') throw Error('extra_slots: nonliteral initializer');
        rows.push([match[1],match[2],String(cp.getString(ops.get(p-1).operands[0]))]);
    }
    java.lang.System.out.write(new java.lang.String(JSON.stringify(rows)).getBytes('UTF-8'));
    java.lang.System.out.flush();
}
function initialObjectWrites(abc) {
    var pool = abc.constants, body = null;
    function name(id) { return String(pool.getString(pool.getMultiname(id).name_index)); }
    for (var i = 0; i < abc.instance_info.size(); ++i) {
        var instance = abc.instance_info.get(i);
        if (name(instance.name_index) !== 'MainTimeline') continue;
        var traits = instance.instance_traits.traits;
        for (var j = 0; j < traits.size(); ++j) {
            var t = traits.get(j);
            if (t.kindType !== 1 || name(t.name_index) !== 'frame5') continue;
            if (body !== null) throw Error('Ambiguous preset initializer');
            body = abc.findBody(t.method_info);
        }
    }
    if (!body) throw Error('Missing preset initializer');
    var ins = body.getCode().code, writes = [];
    function op(p) { return p < 0 ? '' : String(ins.get(p).definition.instructionName); }
    // Only the straight-line initializer. The later branch reads the saved object records.
    for (var p = 0; p < ins.size(); ++p) {
        var kind = op(p);
        if (/^(if|jump|lookupswitch|return|throw)/.test(kind)) break;
        if (kind !== 'initproperty' && kind !== 'setproperty') continue;
        var field = /^(object(?:tint|y|outline|shadow|color[1-4]|tintcolor)?x)([1-9][0-9]*)$/.exec(name(ins.get(p).operands[0]));
        if (!field) continue;
        if (op(p-2) !== 'getlocal0') throw Error('Expected direct object initializer');
        var rhs = ins.get(p-1), a = Number(rhs.operands[0]), value;
        switch (op(p-1)) {
            case 'pushstring': value = String(pool.getString(a)); break;
            case 'pushbyte': case 'pushshort': value = a; break;
            case 'pushint': value = Number(pool.getInt(a)); break;
            case 'pushuint': value = Number(pool.getUInt(a)); break;
            default: throw Error('Expected literal object initializer');
        }
        writes.push([Number(field[2]), field[1], value]);
    }
    return writes;
}
function exportPresetData() {
    var abc = auditedABC(), pool = abc.constants;
    // Audited first-game selectors, in destination slot order, not pool order.
    var ids = [29911, 29912, 29915, 30282, 29917, 29918, 29920, 29919, 29913, 29914];
    var codes = ids.map(function(id) { return String(pool.getString(id)); });
    var clubs = [];
    for (var club = 1; club <= 40; ++club) {
        // Audited identity labels; six are shared with another table in the pool.
        var nameId = club === 1 ? 35048 : club <= 7 ? 33201 + 2*(club-2) : 35049 + club-8;
        var entries = [], count = club === 1 ? 80 : 10;
        for (var pick = 1; pick <= count; ++pick) {
            if (club === 1 && pick === 1) entries.push({pick:pick, status:'randomizer'});
            else {
                // The second run skips two unreachable records after the first eight pages.
                var codeId = (club === 1 ? 29910 : 29992 + 10*(club-2)) + pick-1;
                entries.push({pick:pick, code:String(pool.getString(codeId))});
            }
        }
        clubs.push({id:club, name:String(pool.getString(nameId)), entries:entries});
    }
    java.lang.System.out.write(new java.lang.String(JSON.stringify({initial:codes, clubs:clubs, objectWrites:initialObjectWrites(abc)})).getBytes('UTF-8'));
    java.lang.System.out.flush();
}
function exportArcadeMessages(path) {
    var pool = auditedStringPool(), result = {intro:[], roll:[]};
    for (var i = 0; i < 6; ++i) result.intro.push(String(pool.getString(34761-i)));
    for (var j = 0; j < 100; ++j) result.roll.push(String(pool.getString(33398+j)));
    Files.write(Paths.get(path), new java.lang.String(JSON.stringify(result)).getBytes('UTF-8'));
}
function exportTexts(path) {
    var kinds = {11:'DefineText', 33:'DefineText2', 37:'DefineEditText'};
    var fieldReadOnly = Java.type('com.jpexs.decompiler.flash.tags.DefineEditTextTag').class.getField('readOnly');
    var fonts = {}, links = {}, pending = [], counts = {DefineText:0, DefineText2:0, DefineEditText:0};
    var ended = false;
    while (input.available() > 0) {
        var stub = input.readTag(swf, 0, input.getPos(), false, false, false, true), code = stub.getId();
        if (code === 0) { ended = true; break; }
        if (code in kinds) { pending.push(resolve(stub)); ++counts[kinds[code]]; }
        else if (code === 48 || code === 75) { var f = resolve(stub); fonts[f.getCharacterId()] = f.codeTable; }
        else if (code === 13 || code === 62) { var info = resolve(stub); fonts[info.fontID] = info.codeTable; }
        else if (code === 76) { var names = resolve(stub); for (var j=0; j<names.tags.size(); ++j) links[String(names.names.get(j))] = Number(names.tags.get(j)); }
    }
    if (!ended) throw Error('Missing End tag in text scan');
    function bytes(c, alpha) { return [c.red,c.green,c.blue,alpha ? c.alpha : 255]; }
    var rows = pending.map(function(t) {
        var kind = String(t.getTagName()), row = {id:t.getCharacterId(),tag:kind,bounds:rect(t.getRect())};
        if (kind === 'DefineEditText') {
            row.font_id = t.hasFont ? t.fontId : null;
            if (t.hasFontClass && row.font_id === null) {
                if (!(String(t.fontClass) in links)) throw Error('Missing font class in field ' + row.id);
                row.font_id = links[String(t.fontClass)];
            }
            row.font_height = t.hasFont || t.hasFontClass ? t.fontHeight/20 : null;
            row.color = t.hasTextColor ? bytes(t.textColor,true) : null;
            row.align = t.hasLayout ? ['left','right','center','justify'][t.align] : 'left';
            row.left_margin = t.hasLayout ? t.leftMargin/20 : 0; row.right_margin = t.hasLayout ? t.rightMargin/20 : 0;
            row.indent = t.hasLayout ? t.indent/20 : 0; row.leading = t.hasLayout ? t.leading/20 : 0;
            row.initial_text = t.hasText ? String(t.initialText) : null; row.variable_name = String(t.variableName);
            row.word_wrap = !!t.wordWrap; row.multiline = !!t.multiline; row.read_only = fieldReadOnly.getBoolean(t); row.html = !!t.html;
        } else {
            row.text_matrix = matrix(t.textMatrix); row.runs = [];
            var id = null, height = null, rgba = [0,0,0,255], x = 0, y = 0;
            for (var r=0; r<t.textRecords.size(); ++r) {
                var rec = t.textRecords.get(r);
                if (rec.styleFlagsHasFont) { id = rec.fontId; height = rec.textHeight/20; }
                if (rec.styleFlagsHasColor) rgba = bytes(kind === 'DefineText2' ? rec.textColorA : rec.textColor, kind === 'DefineText2');
                if (rec.styleFlagsHasXOffset) x = rec.xOffset;
                if (rec.styleFlagsHasYOffset) y = rec.yOffset;
                var run = {font_id:id,font_height:height,color:rgba,x_offset:x/20,y_offset:y/20,glyphs:[],text:''};
                for (var g=0; g<rec.glyphEntries.size(); ++g) {
                    var e = rec.glyphEntries.get(g), gi = e.glyphIndex, table = fonts[id];
                    run.glyphs.push([gi,e.glyphAdvance/20]); x += e.glyphAdvance;
                    if (!table || gi >= table.size()) { run.text += '\uFFFD'; row.diagnostic = 'unmapped_glyph'; }
                    else run.text += String.fromCharCode(Number(table.get(gi)));
                }
                row.runs.push(run);
            }
        }
        if (row.bounds[2] < row.bounds[0] || row.bounds[3] < row.bounds[1]) row.diagnostic = 'inverted_bounds';
        return row;
    });
    var writer = Files.newBufferedWriter(Paths.get(path));
    try { writer.write(JSON.stringify({tag_counts:counts,texts:rows})); } finally { writer.close(); }
}
// Typography inventory and TrueType export. Glyph outlines are converted by FFDec; no text is rendered.
function exportFonts(reportPath) {
    var exporter = new (Java.type('com.jpexs.decompiler.flash.exporters.FontExporter'))();
    var mode = Java.type('com.jpexs.decompiler.flash.exporters.modes.FontExportMode').TTF;
    var File = Java.type('java.io.File');
    var codes = {10:'DefineFont', 13:'DefineFontInfo', 48:'DefineFont2', 62:'DefineFontInfo2', 73:'DefineFontAlignZones',
        74:'CSMTextSettings', 75:'DefineFont3', 88:'DefineFontName', 91:'DefineFont4', 11:'DefineText', 33:'DefineText2',
        37:'DefineEditText'};
    var counts = {}, fonts = {}, order = [], names = {}, staticRefs = {}, editRefs = {}, classRefs = Object.create(null);
    Object.keys(codes).forEach(function(k) { counts[codes[k]] = 0; });
    function bump(map, key) { map[key] = (map[key] || 0) + 1; }
    var ended = false;
    // Dictionary definitions only occur on the main timeline, never inside a sprite.
    while (input.available() > 0) {
        var stub = input.readTag(swf, 0, input.getPos(), false, false, false, true), code = stub.getId();
        if (code === 0) { ended = true; break; }
        if (code in codes) ++counts[codes[code]];
        if (code === 76) {
            var links = resolve(stub);
            for (var j = 0; j < links.tags.size(); ++j) {
                var linked = Number(links.tags.get(j)), name = String(links.names.get(j));
                if (linked in classes || name in idsByName) throw Error('Ambiguous SymbolClass: ' + linked);
                classes[linked] = name; idsByName[name] = linked;
            }
        } else if (code === 10 || code === 48 || code === 75 || code === 91) {
            var t = resolve(stub), id = t.getCharacterId();
            if (id in fonts) throw Error('Duplicate font ID: ' + id);
            fonts[id] = t; order.push(id); swf.addTag(t);
        } else if (code === 88) {
            var label = resolve(stub); names[label.fontId] = String(label.fontName);
        } else if (code === 11 || code === 33) {
            var text = resolve(stub), used = {};
            for (var r = 0; r < text.textRecords.size(); ++r) {
                var rec = text.textRecords.get(r);
                if (rec.styleFlagsHasFont) used[rec.fontId] = true;
            }
            Object.keys(used).forEach(function(key) { bump(staticRefs, key); });
        } else if (code === 37) {
            var edit = resolve(stub);
            if (edit.hasFont) bump(editRefs, edit.fontId);
            else if (edit.hasFontClass) bump(classRefs, String(edit.fontClass));
        }
    }
    if (!ended) throw Error('Missing End tag in font scan');
    Object.keys(classRefs).forEach(function(name) {
        if (!(name in idsByName)) throw Error('Unknown font class: ' + name);
        editRefs[idsByName[name]] = (editRefs[idsByName[name]] || 0) + classRefs[name];
    });
    [staticRefs, editRefs].forEach(function(refs) {
        Object.keys(refs).forEach(function(id) { if (!(id in fonts)) throw Error('Missing font definition: ' + id); });
    });
    swf.updateCharacters();
    var rows = order.map(function(id) {
        var t = fonts[id], kind = String(t.getTagName());
        var row = {id:id, tag:kind, symbol:id in classes ? classes[id] : null, name:id in names ? names[id] : null,
            bold:false, italic:false, glyph_count:null, layout:null,
            static_text_refs:staticRefs[id] || 0, edit_text_refs:editRefs[id] || 0};
        if (kind === 'DefineFont4') {
            // Embedded CFF data: not converted by this exporter.
            if (t.fontName) row.name = String(t.fontName);
            row.bold = !!t.fontFlagsBold; row.italic = !!t.fontFlagsItalic; row.diagnostic = 'unsupported_tag';
            return row;
        }
        var count = t.getGlyphShapeTable().size();
        row.glyph_count = count;
        if (kind === 'DefineFont') { row.diagnostic = 'unsupported_tag'; return row; }
        if (t.fontName) row.name = String(t.fontName);
        row.bold = !!t.isBold(); row.italic = !!t.isItalic();
        var divider = Number(t.getDivider());
        if (t.hasLayout()) row.layout = {em_square:1024 * divider, ascent:t.fontAscent, descent:t.fontDescent, leading:t.fontLeading};
        if (count === 0) { row.diagnostic = 'no_glyphs'; return row; }
        // The exporter stores a UI16 per code in a format 4 table whose own length is a UI16: this many cannot fit.
        if (count > 32767) { row.diagnostic = 'cmap_overflow'; return row; }
        row.codes = []; row.advances = t.hasLayout() ? [] : null;
        for (var i = 0; i < count; ++i) {
            row.codes.push(Number(t.codeTable.get(i)));
            if (row.advances) row.advances.push(Number(t.fontAdvanceTable.get(i)) / divider);
        }
        row.format = 'ttf'; row.file = id + '.ttf';
        exporter.exportFont(t, mode, new File(output.resolve(row.file).toString()));
        return row;
    });
    var writer = Files.newBufferedWriter(Paths.get(reportPath));
    try { writer.write(JSON.stringify({fonts:rows, tag_counts:counts})); } finally { writer.close(); }
}
function exportAudio(reportPath) {
    var exporter = new (Java.type('com.jpexs.decompiler.flash.exporters.SoundExporter'))();
    var mode = Java.type('com.jpexs.decompiler.flash.exporters.modes.SoundExportMode').MP3_WAV;
    var sounds = {}, refs = {}, named = Object.create(null);
    var codes = {14:'DefineSound', 15:'StartSound', 17:'DefineButtonSound', 18:'SoundStreamHead',
        19:'SoundStreamBlock', 45:'SoundStreamHead2', 89:'StartSound2'};
    var counts = {};
    Object.keys(codes).forEach(function(k) { counts[codes[k]] = 0; });
    function walk(stream) {
        while (stream.available() > 0) {
            var stub = stream.readTag(swf, 0, stream.getPos(), false, false, false, true);
            var code = stub.getId();
            if (code === 0) return;
            if (code in codes) ++counts[codes[code]];
            if (code === 39) {
                var child = stub.getDataStream();
                child.readUI16('spriteId'); child.readUI16('frameCount'); walk(child);
            } else if (code === 76) {
                var links = resolve(stub);
                for (var j = 0; j < links.tags.size(); ++j) {
                    var id = Number(links.tags.get(j)), name = String(links.names.get(j));
                    if (id in classes || name in idsByName) throw Error('Ambiguous SymbolClass: ' + id);
                    classes[id] = name; idsByName[name] = id;
                }
            } else if (code === 14) {
                var t = resolve(stub), id = t.soundId, codec = t.getSoundFormatId();
                if (id in sounds) throw Error('Duplicate DefineSound: ' + id);
                var row = {id:id, codec_id:codec, sample_count:t.soundSampleCount, bits:t.soundSize ? 16 : 8,
                    channels:t.soundType ? 2 : 1, sample_rate:[5512,11025,22050,44100][t.soundRate]};
                sounds[id] = row;
                if ([0,1,2,3].indexOf(codec) < 0) { row.diagnostic = 'unsupported_codec'; continue; }
                row.format = codec === 2 ? 'mp3' : 'wav'; row.file = id + '.' + row.format;
                var out = Files.newOutputStream(output.resolve(row.file));
                try { exporter.exportSound(out, t, mode); } finally { out.close(); }
            } else if (code === 15) { refs[resolve(stub).soundId] = true;
            } else if (code === 89) { named[String(resolve(stub).soundClassName)] = true;
            } else if (code === 17) {
                var button = resolve(stub);
                for (var k = 0; k < 4; ++k) if (button['buttonSoundChar' + k]) refs[button['buttonSoundChar' + k]] = true;
            }
        }
        throw Error('Missing End tag in audio scan');
    }
    walk(input);
    Object.keys(named).forEach(function(name) {
        if (!(name in idsByName)) throw Error('Unknown StartSound2 class: ' + name);
        refs[idsByName[name]] = true;
    });
    Object.keys(refs).forEach(function(id) { if (!(id in sounds)) throw Error('Missing DefineSound: ' + id); });
    var rows = Object.keys(sounds).map(function(id) {
        var row = sounds[id]; row.symbol = id in classes ? classes[id] : null; row.timeline_ref = id in refs;
        return row;
    });
    var writer = Files.newBufferedWriter(Paths.get(reportPath));
    try { writer.write(JSON.stringify({sounds:rows, tag_counts:counts})); } finally { writer.close(); }
}
var ended = false;
while (input.available() > 0) {
    var s = input.readTag(swf, 0, input.getPos(), false, false, false, true);
    var code = s.getId(), types = known.get(code);
    if (code === 0) { ended = true; break; }
    if (needGeometry && code === 8) {
        swf.addTag(resolve(s)); // DefineBits can refer to shared JPEGTables.
    } else if (!leavesOnly && !raster && code === 76) {
        var links = resolve(s);
        for (var i = 0; i < links.tags.size(); ++i) {
            var id = Number(links.tags.get(i)), name = String(links.names.get(i));
            if (id in classes || name in idsByName) throw Error('Ambiguous SymbolClass: ' + id);
            classes[id] = name; idsByName[name] = id;
        }
    } else if (types && Character.class.isAssignableFrom(types.get(0).getCls())) {
        // SWF dictionary definitions start with their UI16 CharacterID. Only
        // resolve reachable definitions: the stage also contains large ABC/media tags.
        var payload = s.getDataStream(), start = payload.getPos();
        var id = payload.readUI16('CharacterID');
        payload.seek(start);
        if (id in definitions) throw Error('Duplicate dictionary ID ' + id);
        definitions[id] = s;
    }
}
if (!ended) throw Error('Missing End tag');
if (!needGeometry && !(rootName in idsByName)) throw Error('Missing exact SymbolClass root ' + rootName);
var root = needGeometry ? null : idsByName[rootName];
var queue = needGeometry ? JSON.parse(String(Files.readAllLines(Paths.get(arguments[4])).get(0))) : [root];
function exportRaster(ids, zoom) {
    function api(name) { return Java.type('com.jpexs.decompiler.flash.' + name); }
    var config = api('configuration.Configuration');
    config.as3ExportNamesUseClassNamesOnly.set(false);
    config.useMsaaForExport.set(false);
    var shapes = new (api('exporters.ShapeExporter'))(), images = new (api('exporters.ImageExporter'))();
    var shapeSettings = new (api('exporters.settings.ShapeExportSettings'))(api('exporters.modes.ShapeExportMode').PNG, zoom);
    var imageSettings = new (api('exporters.settings.ImageExportSettings'))(api('exporters.modes.ImageExportMode').PNG);
    var List = Java.type('java.util.ArrayList');
    var Tags = api('ReadOnlyTagList'), Shape = api('tags.base.ShapeTag'), Image = api('tags.base.ImageTag');
    var handler = new (api('AbortRetryIgnoreHandler'))({handle:function(err) { throw Error(String(err)); },
        getNewInstance:function() { return handler; }});
    var shapeDir = Files.createDirectory(output.resolve('shapes')), imageDir = Files.createDirectory(output.resolve('images'));
    // Bitmap fills need their dictionary images, not standalone PNGs in the index.
    var loaded = {};
    function image(id, tag) {
        if (!loaded[id]) {
            if (!(id in definitions)) throw Error('Missing bitmap dependency: ' + id);
            var t = tag || resolve(definitions[id]);
            if (!(t instanceof Image)) throw Error('Expected bitmap dependency: ' + id);
            swf.addTag(t); loaded[id] = t;
        }
        return loaded[id];
    }
    // getNeededCharacters filters against already registered images. Inspect decoded
    // styles instead, including line fills and replacement style tables in shape records.
    function fill(style) {
        if (style && style.hasBitmap() && (style.bitmapId !== 65535 || 65535 in definitions)) image(style.bitmapId);
    }
    function styles(container) {
        var fills = container.fillStyles.fillStyles, lines = container.lineStyles.lineStyles2;
        for (var j = 0; j < fills.length; ++j) fill(fills[j]);
        if (lines) for (var j = 0; j < lines.length; ++j) if (lines[j].hasFillFlag) fill(lines[j].fillType);
    }
    for (var start = 0; start < ids.length; start += 128) {
        var ss = new List(), ii = new List();
        for (var j = start; j < Math.min(start+128, ids.length); ++j) {
            var id = ids[j], leaf = loaded[id] || resolve(definitions[id]);
            if (leaf instanceof Shape) {
                var shape = leaf.getShapes(); styles(shape);
                var records = shape.shapeRecords.iterator();
                while (records.hasNext()) { var record = records.next(); if (record.stateNewStyles) styles(record); }
                ss.add(leaf);
            }
            else if (leaf instanceof Image) ii.add(image(id, leaf));
            else throw Error('Not a raster leaf: ' + id);
        }
        swf.updateCharacters();
        if (!ss.isEmpty()) shapes.exportShapes(handler, String(shapeDir), swf, new Tags(ss), shapeSettings, null, 1, 1);
        if (!ii.isEmpty()) images.exportImages(handler, String(imageDir), new Tags(ii), imageSettings, null);
        swf.clearShapeCache();
        Object.keys(loaded).forEach(function(key) { loaded[key].clearCache(); });
    }
}
if (raster) { exportRaster(queue, Number(arguments[5])); exit(0); }
var visited = {}, writer = Files.newBufferedWriter(output);
function line(obj) { writer.write(JSON.stringify(obj)); writer.newLine(); }
function matrix(m) {
    return [m.hasScale ? m.scaleX : 1, m.hasRotate ? m.rotateSkew0 : 0,
        m.hasRotate ? m.rotateSkew1 : 0, m.hasScale ? m.scaleY : 1, m.translateX/20, m.translateY/20];
}
function color(c) {
    return [[c.getRedMulti()/256, c.getGreenMulti()/256, c.getBlueMulti()/256, c.getAlphaMulti()/256],
        [c.getRedAdd(), c.getGreenAdd(), c.getBlueAdd(), c.getAlphaAdd()]];
}
function rect(r) { return [r.Xmin/20, r.Ymin/20, r.Xmax/20, r.Ymax/20]; }
try {
    line({root:root});
    for (var q = 0; q < queue.length; ++q) {
        var id = queue[q];
        if (visited[id]) continue;
        visited[id] = true;
        if (!(id in definitions)) throw Error('Missing CharacterID ' + id);
        var t = resolve(definitions[id]), kind = String(t.getTagName());
        if (t.getCharacterId() !== id) throw Error('Dictionary / decoded ID mismatch: ' + id);
        var out = {id:id, kind:kind, name:id in classes ? classes[id] : null};
        if (needGeometry && (leavesOnly || kind !== 'DefineSprite')) {
            if (/^DefineShape[234]?$/.test(kind)) {
                var r = t.shapeBounds;
                out.geometry = {type:'shape', offset_x:r.Xmin/20, offset_y:r.Ymin/20,
                    width:(r.Xmax-r.Xmin)/20, height:(r.Ymax-r.Ymin)/20};
            } else if (/^DefineBits/.test(kind)) {
                var size = t.getImageDimension();
                if (!size) throw Error('Missing native image dimensions: ' + id);
                out.geometry = {type:'bitmap', offset_x:0, offset_y:0, width:size.getWidth(), height:size.getHeight()};
            }
        } else if (kind === 'DefineSprite') {
            out.count = t.frameCount; out.events = [];
            var tags = t.getTags(), frame = 1;
            for (var i = 0; i < tags.size(); ++i) {
                var p = tags.get(i), tag = String(p.getTagName());
                var ctx = ' parent=' + id + ' frame=' + frame + ' depth=';
                if (p instanceof Place) {
                    var old = p.getPlaceObjectNum() === 1;
                    var e = {op:'place', depth:p.depth, move:p.flagMove()};
                    if (old || p.placeFlagHasCharacter) e.id = p.getCharacterId();
                    else if (p.placeFlagHasClassName) e.id = idsByName[String(p.getClassName())];
                    if ((old || p.placeFlagHasCharacter || p.placeFlagHasClassName) && !(e.id in definitions))
                        throw Error('Unresolved character ' + e.id + ctx + p.depth);
                    if ('id' in e) queue.push(e.id);
                    if (old || p.placeFlagHasMatrix) e.m = matrix(p.getMatrix());
                    if ((old && p.getColorTransform() !== null) || p.placeFlagHasColorTransform) e.c = color(p.getColorTransform());
                    if (p.placeFlagHasName) e.name = String(p.getInstanceName());
                    if (p.placeFlagHasClipDepth) e.clip = p.getClipDepth();
                    if (p.placeFlagHasFilterList && !p.getFilters().isEmpty()) e.filtered = true;
                    if (p.placeFlagHasFilterList && p.getFilters().isEmpty()) e.filtered = false;
                    if (p.placeFlagHasRatio) e.ratio = p.getRatio();
                    if (p.placeFlagHasVisible) {
                        var visible = p.getVisible(); // isVisible() loses invalid UI8 values.
                        if (visible !== 0 && visible !== 1) throw Error('Invalid Visible UI8=' + visible + ctx + p.depth);
                        e.visible = visible === 1;
                    }
                    if (p.placeFlagHasImage) e.isImage = true;
                    out.events.push(e);
                } else if (tag === 'RemoveObject' || tag === 'RemoveObject2') {
                    var e = {op:'remove', depth:p.depth};
                    if (tag === 'RemoveObject') e.id = p.characterId;
                    out.events.push(e);
                } else if (tag === 'FrameLabel') out.events.push({op:'label', name:String(labelName.get(p))});
                else if (tag === 'ShowFrame') { out.events.push({op:'show'}); ++frame; }
                else if ((byRootId && tag === 'VideoFrame') || !/^(End|StartSound2?|SoundStreamHead2?|SoundStreamBlock|DoAction|DoInitAction|VideoFrame)$/.test(tag)) {
                    if (!byRootId) throw Error('Unrecognized sprite control ' + tag + ctx + 'n/a');
                    if (!out.unknownControls) out.unknownControls = [];
                    out.unknownControls.push({frame:frame, tag:tag});
                }
            }
            if (out.count !== frame - 1) throw Error('ShowFrame count mismatch: parent=' + id + ' frame=' + frame + ' depth=n/a');
        } else if (/^DefineShape[234]?$/.test(kind)) out.rect = rect(t.shapeBounds);
        else if (/^Define(Text2?|EditText)$/.test(kind)) out.rect = rect(t.getRect());
        else if (/^DefineBits/.test(kind)) out.rect = rect(t.getRect());
        line(out);
    }
} finally { writer.close(); }
