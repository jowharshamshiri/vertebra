#!/bin/bash
# Copyright 2026 The vertebra contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that vertebra's tests find defects: breaks one thing in each of many copies of the can, and checks that the test named for
# it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those defects. The tests run with proofs off, since no
# contract says what XML is.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
finders=()

is_wanted() { [ "$only" = "  " ] || [[ $only == *" $1 "* ]]; }

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  is_wanted "$name" || return 0
  names+=("$name")
  finders+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

mutant char-fffe some_characters_are_in_no_document chars.rt ''\''\u{fffe}'\'' | '\''\u{ffff}'\'' => false' ''\''\u{ffff}'\'' => false'
mutant char-control some_characters_are_in_no_document chars.rt '_ => c >= '\'' '\'',' '_ => c > '\''\u{1}'\'','
mutant name-start-range a_tree_has_what_the_text_has chars.rt ''\''\u{37f}'\''..='\''\u{1fff}'\''' ''\''\u{380}'\''..='\''\u{1fff}'\'''
mutant name-start-times tags_have_to_be_whole chars.rt ''\''\u{c0}'\''..='\''\u{d6}'\'' | '\''\u{d8}'\''..='\''\u{f6}'\''' ''\''\u{c0}'\''..='\''\u{f6}'\'''
mutant name-dot a_tree_has_what_the_text_has chars.rt ''\''\u{b7}'\'' | '\''\u{300}'\''' ''\''\u{300}'\'''
mutant public-char declarations_have_their_grammar chars.rt 'b'\''$'\'' | b'\''_'\'' | b'\''%'\'' => true' 'b'\''$'\'' | b'\''_'\'' | b'\''%'\'' | b'\''{'\'' => true'
mutant unchecked-characters some_characters_are_in_no_document parse.rt '        check_characters(text)?;
' ''
mutant end-kind tags_have_to_be_whole scan.rt 'if self.is_at_end() { XmlErrorKind::UnexpectedEnd } else { kind }' 'kind'
mutant name-first tags_have_to_be_whole scan.rt 'Some(first) if is_name_start(first) => Ok(name),
            _ => {' 'Some(_) => Ok(name),
            _ => {'
mutant plain-name names_are_in_their_namespaces scan.rt 'if has_byte(name, b'\'':'\'') { Err' 'if false { Err'
mutant comment-hyphens other_markup_has_its_rules scan.rt 'self.until("--") else' 'self.until("-->") else'
mutant target-xml other_markup_has_its_rules scan.rt 'target.eq_ignore_ascii_case("xml")' 'target == "xml"'
mutant instruction-space other_markup_has_its_rules scan.rt '        self.expect_space(XmlErrorKind::InvalidInstruction)?;
' '        self.space();
'
mutant reference-wraps other_markup_has_its_rules scan.rt 'number.saturating_mul(base).saturating_add(digit)' 'number.wrapping_mul(base).wrapping_add(digit)'
mutant reference-char other_markup_has_its_rules scan.rt 'Some(c) if crate::chars::is_char(c) => Ok' 'Some(c) => Ok'
mutant reference-end other_markup_has_its_rules scan.rt '        if !self.eat(";") {
            return Err(fault);
        }
        Ok(match name' '        self.eat(";");
        Ok(match name'
mutant reference-quot text_is_put_together scan.rt '"quot" => Reference::Character('\''"'\''),
' ''
mutant cdata-end other_markup_has_its_rules content.rt 'if byte == b'\'']'\'' && starts_at(text, end, "]]>") {' 'if false {'
mutant text-lines line_ends_are_line_feeds content.rt 'if frame.buffer == Buffer::Source && crate::scan::has_byte(text, b'\''\r'\'') {' 'if false {'
mutant text-lines-entity line_ends_are_line_feeds content.rt 'if frame.buffer == Buffer::Source && crate::scan::has_byte(text, b'\''\r'\'') {' 'if crate::scan::has_byte(text, b'\''\r'\'') {'
mutant kept-lines line_ends_are_line_feeds store.rt 'if buffer == Buffer::Source && has_byte(text, b'\''\r'\'') {' 'if false {'
mutant lines-pair line_ends_are_line_feeds store.rt '        let follows = returned && c == '\''\n'\'';
        returned = c == '\''\r'\'';
        if !follows {
            out.push(if c == '\''\r'\''' '        let follows = false;
        returned = c == '\''\r'\'';
        if !follows {
            out.push(if c == '\''\r'\'''
mutant text-empty text_is_put_together store.rt '        if text.len() == 0 {
            return;
        }
' ''
mutant text-first-piece text_is_put_together store.rt 'self.made.push_str(copy.as_str());' ''
mutant text-ends-at-comment a_tree_has_what_the_text_has content.rt '        let parent = self.parent();
        self.store.end_text(parent);
' '        let parent = self.parent();
'
mutant text-ends-at-end-tag text_is_put_together content.rt '        self.store.end_text(self.parent());
        let Some(open) =' '        let Some(open) ='
mutant value-plain line_ends_are_line_feeds store.rt 'if byte < b'\'' '\'' || byte == b'\''&'\'' ||' 'if byte == b'\''&'\'' ||'
mutant value-plain-tokens values_are_normalized store.rt 'if !is_tokenized && is_plain_value(text)' 'if is_plain_value(text)'
mutant value-tokens values_are_normalized store.rt '        if is_tokenized {
            push_words' '        if false {
            push_words'
mutant value-pair line_ends_are_line_feeds store.rt 'returned = is_source && c == '\''\r'\'';' 'returned = false;'
mutant value-space values_are_normalized store.rt 'if c == '\''\t'\'' || c == '\''\n'\'' || c == '\''\r'\'' { '\'' '\'' }' 'if c == '\''\t'\'' || c == '\''\r'\'' { '\'' '\'' }'
mutant value-markup tags_have_to_be_whole store.rt 'if byte == b'\''<'\'' {
                return Err' 'if false {
                return Err'
mutant value-markup-entity entities_are_read_in_their_place store.rt 'if byte == b'\''<'\'' {
                return Err' 'if byte == b'\''<'\'' && outer.len() == 0 {
                return Err'
mutant words-ends values_are_normalized store.rt 'has_space = has_word;' 'has_space = true;'
mutant words-runs values_are_normalized store.rt '        has_word = true;
        has_space = false;' '        has_word = true;'
mutant entity-first entities_are_read_in_their_place store.rt 'if at(&self.of_symbol, symbol) == NONE {' 'if true {'
mutant entity-recursion entities_are_read_in_their_place store.rt 'if at(&self.being_read, entity) != NONE {' 'if false {'
mutant entity-leaves entities_are_read_in_their_place store.rt 'put(&mut self.being_read, entity, NONE);' ''
mutant entity-cost entities_make_no_more_than_the_limit store.rt 'pub(crate) const COST: usize = 16;' 'pub(crate) const COST: usize = 0;'
mutant entity-limit entities_make_no_more_than_the_limit store.rt 'if cost > self.left {' 'if cost >= self.left {'
mutant entity-unspent entities_make_no_more_than_the_limit store.rt '        self.left -= cost;
' ''
mutant entity-external nothing_outside_of_the_text_is_read store.rt 'Some(&EntityKind::External) => Err(XmlErrorKind::ExternalEntity)' 'Some(&EntityKind::External) => Ok((index, 0, ""))'
mutant entity-unparsed nothing_outside_of_the_text_is_read store.rt 'Some(&EntityKind::Unparsed) => Err(XmlErrorKind::UnparsedEntity)' 'Some(&EntityKind::Unparsed) => Err(XmlErrorKind::ExternalEntity)'
mutant entity-whole-open entities_are_read_in_their_place content.rt 'if reader.open.len() != frame.depth {' 'if false {'
mutant entity-whole-close entities_are_read_in_their_place content.rt 'if self.open.len() <= frame.depth && frame.buffer != Buffer::Source {' 'if false {'
mutant entity-whole-kind entities_are_read_in_their_place doctype.rt 'XmlErrorKind::UnexpectedEnd => XmlErrorKind::EntityNotWhole,' 'XmlErrorKind::UnexpectedEnd => XmlErrorKind::UnexpectedEnd,'
mutant entity-place entities_are_read_in_their_place content.rt 'Err(fault) if is_within => return Err(Fault { kind: whole(fault.kind), at: reader.reference.0 }),' 'Err(fault) if is_within => return Err(Fault { kind: whole(fault.kind), at: fault.at }),'
mutant entity-range what_an_entity_made_stands_at_its_reference content.rt 'if frame.buffer == Buffer::Source { (start, frame.cursor.at) } else { self.reference }' '(start, frame.cursor.at)'
mutant entity-range-inner what_an_entity_made_stands_at_its_reference content.rt '                if !is_within {
                    self.reference =' '                if true {
                    self.reference ='
mutant entity-range-attribute what_an_entity_made_stands_at_its_reference content.rt 'let (start, end) = if frame.buffer != Buffer::Source {' 'let (start, end) = if false {'
mutant entity-predefined entities_are_read_in_their_place doctype.rt 'if !is_parameter && !may_be_declared(name, &text) {' 'if false {'
mutant entity-lt-plain entities_are_read_in_their_place doctype.rt '"lt" => ('\''<'\'', false),' '"lt" => ('\''<'\'', true),'
mutant entity-value-references entities_are_read_in_their_place doctype.rt 'let is_character = cursor.starts("&#");' 'let is_character = true;'
mutant entity-value-rest entities_are_read_in_their_place doctype.rt '    push_piece(&mut out, slice(quoted, from, quoted.len()), is_source);
' ''
mutant entity-value-lines line_ends_are_line_feeds doctype.rt 'if is_source && has_byte(text, b'\''\r'\'') {' 'if false {'
mutant tag-mismatch tags_have_to_be_whole content.rt 'if open.name != name {' 'if false {'
mutant tag-end-space a_tree_has_what_the_text_has content.rt '        let name = frame.cursor.name()?;
        frame.cursor.space();
' '        let name = frame.cursor.name()?;
'
mutant tag-space tags_have_to_be_whole content.rt '            if !has_space {
                break;
            }
            let start =' '            let start ='
mutant tag-repeated-elsewhere names_are_in_their_namespaces content.rt '        self.tag = self.tag.saturating_add(1);
' ''
mutant depth nesting_has_a_limit content.rt 'if self.open.len() >= self.max_depth {' 'if self.open.len() > self.max_depth {'
mutant node-after an_element_knows_its_place content.rt '            node.after = after;
' ''
mutant node-end everything_has_a_range content.rt '            node.end = short(end);
' ''
mutant instruction-data a_tree_has_what_the_text_has content.rt 'frame.cursor.at.saturating_sub(2).saturating_sub(data.len())' 'frame.cursor.at.saturating_sub(data.len())'
mutant ns-unbind names_are_in_their_namespaces content.rt 'put(&mut self.bound, binding.prefix, binding.hidden);' ''
mutant ns-unbind-hidden names_are_in_their_namespaces content.rt 'put(&mut self.bound, binding.prefix, binding.hidden);' 'put(&mut self.bound, binding.prefix, NONE);'
mutant ns-unbind-empty names_are_in_their_namespaces content.rt '        if is_empty {
            self.unbind(bindings, scope);' '        if is_empty {'
mutant ns-scope an_element_knows_its_place content.rt '        self.scope = scope;
' ''
mutant ns-repeated names_are_in_their_namespaces content.rt 'if last.0 == namespace && last.1 == name {' 'if false {'
mutant ns-repeated-prefixes names_are_in_their_namespaces content.rt 'if last.0 == namespace && last.1 == name {' 'if last.1 == name {'
mutant ns-split-colons names_are_in_their_namespaces store.rt ' && !has_byte(local, b'\'':'\'') =>' ' =>'
mutant ns-split-empty names_are_in_their_namespaces store.rt 'Some(first) if prefix.len() > 0 && is_name_start(first)' 'Some(first) if is_name_start(first)'
mutant ns-split-start names_are_in_their_namespaces store.rt 'prefix.len() > 0 && is_name_start(first)' 'prefix.len() > 0 && first != '\'':'\'''
mutant root-second a_document_has_one_root parse.rt '        if !cursor.is_at_end() {
            return Err(Fault { kind: XmlErrorKind::OutsideRoot, at: cursor.at });
        }
        let Declared' '        let Declared'
mutant root-none a_document_has_one_root parse.rt '        if cursor.is_at_end() {
            return Err(Fault { kind: XmlErrorKind::NoRoot, at: cursor.at });
        }
' ''
mutant root-text a_document_has_one_root parse.rt 'if cursor.peek() != b'\''<'\'' {' 'if false {'
mutant doctype-refused a_document_type_can_be_refused parse.rt 'if !self.allows_doctype {' 'if false {'
mutant version-other the_declaration_has_its_order parse.rt 'text.starts_with("1.") && text.len() > 2' 'text.len() > 2'
mutant version-empty the_declaration_has_its_order parse.rt 'text.starts_with("1.") && text.len() > 2' 'text.starts_with("1.")'
mutant version-digits the_declaration_has_its_order parse.rt 'if !byte.is_ascii_digit() {
            return false;' 'if false {
            return false;'
mutant declaration-space the_declaration_has_its_order parse.rt 'if has_space && cursor.eat("encoding") {' 'if cursor.eat("encoding") {'
mutant standalone-value the_declaration_has_its_order parse.rt 'if value != "yes" && value != "no" {' 'if false {'
mutant standalone nothing_outside_of_the_text_is_read parse.rt 'is_standalone = value == "yes";' 'is_standalone = false;'
mutant encoding-name the_declaration_has_its_order parse.rt '            || !is_first && (byte' '            || (byte'
mutant encoding-empty the_declaration_has_its_order parse.rt '    if is_first {
        return Err' '    if false {
        return Err'
mutant encoding-little encodings_are_found parse.rt 'Form::Utf16(true) => is_utf16 && !is_big,' 'Form::Utf16(true) => is_utf16,'
mutant encoding-big encodings_are_found parse.rt 'Form::Utf16(false) => is_utf16 && !is_little,' 'Form::Utf16(false) => is_utf16,'
mutant encoding-decoded encodings_are_found parse.rt 'Form::Decoded => return Ok(()),' 'Form::Decoded => is_utf8,'
mutant encoding-other encodings_are_found parse.rt 'Err(fault) if fault.kind == XmlErrorKind::UnsupportedEncoding => fault,' 'Err(fault) if false => fault,'
mutant utf16-low encodings_are_found parse.rt 'if unit < 0xdc00 || unit > 0xdfff {' 'if false {'
mutant utf16-odd encodings_are_found parse.rt 'high.is_none() && bytes.len() % 2 == 0' 'high.is_none()'
mutant utf16-unmarked encodings_are_found parse.rt '            [b'\''<'\'', 0, ..] => (Form::Utf16(true), 0),
' ''
mutant mark-utf8 encodings_are_found parse.rt '            [0xef, 0xbb, 0xbf, ..] => (Form::Utf8, 3),
' '            [0xef, 0xbb, 0xbf, ..] => (Form::Utf8, 0),
'
mutant mark-str encodings_are_found parse.rt 'let mark = if text.starts_with("\u{feff}") { 3 } else { 0 };' 'let mark = 0;'
mutant offset-units an_error_tells_the_place parse.rt 'units.saturating_mul(2)' 'units'
mutant offset-wide an_error_tells_the_place parse.rt 'units = units.saturating_add(c.len_utf16());' 'units = units.saturating_add(1);'
mutant offset-mark an_error_tells_the_place parse.rt 'offset.saturating_add(mark)' 'offset'
mutant column-bytes places_count_lines_and_characters document.rt 'column = column.saturating_add(1);' 'column = column.saturating_add(c.len_utf8());'
mutant line-return places_count_lines_and_characters document.rt 'if returned && byte != b'\''\n'\'' {' 'if false {'
mutant line-pair places_count_lines_and_characters document.rt 'if returned && byte != b'\''\n'\'' {' 'if returned {'
mutant message-digits an_error_tells_the_place error.rt '    while left >= 10 {' '    while left >= 100 {'
mutant dtd-external-cut nothing_outside_of_the_text_is_read doctype.rt '                self.is_cut = !self.is_standalone;
' ''
mutant dtd-standalone-cut nothing_outside_of_the_text_is_read doctype.rt 'self.is_cut = !self.is_standalone;' 'self.is_cut = true;'
mutant dtd-standalone-unknown nothing_outside_of_the_text_is_read doctype.rt 'None if self.is_standalone => Err' 'None if false => Err'
mutant dtd-cut-values nothing_outside_of_the_text_is_read doctype.rt 'if let Err(fault) = check_value(quoted) {' 'if let Err(fault) = Ok::<(), Fault>(()) {'
mutant dtd-parameter-recursion parameter_entities_stand_between_declarations doctype.rt '                if at(&self.being_read, index) != NONE {' '                if false {'
mutant dtd-parameter-leaves parameter_entities_stand_between_declarations doctype.rt 'put(&mut self.being_read, text.parameter, NONE);' ''
mutant dtd-parameter-cost entities_make_no_more_than_the_limit doctype.rt '                store.spend(text.len())?;
' ''
mutant dtd-parameter-first parameter_entities_stand_between_declarations doctype.rt 'if at(&self.parameter_of, symbol) == NONE {' 'if true {'
mutant dtd-parameter-kind parameter_entities_stand_between_declarations doctype.rt 'if fault.at != before.at && starts_at(cursor.text, fault.at, "%") =>' 'if false =>'
mutant dtd-parameter-value parameter_entities_stand_between_declarations doctype.rt 'if byte == b'\''%'\'' {' 'if false {'
mutant dtd-default-cost entities_make_no_more_than_the_limit content.rt 'if let Err(kind) = self.store.spend(0) {' 'if let Err(kind) = Ok::<(), XmlErrorKind>(()) {'
mutant dtd-default-range defaults_of_attributes_are_added content.rt '            } else if attribute.is_default {
                (tag_start, frame.cursor.at)
' ''
mutant dtd-default-copied parameter_entities_stand_between_declarations doctype.rt '            } else if is_source {
' '            } else if true {
'
mutant dtd-fixed-space declarations_have_their_grammar doctype.rt '            if cursor.eat("#FIXED") {
                cursor.expect_space(WRONG)?;' '            if cursor.eat("#FIXED") {
                cursor.space();'
mutant dtd-type-space declarations_have_their_grammar doctype.rt '            let is_tokenized = attribute_type(cursor)?;
            cursor.expect_space(WRONG)?;' '            let is_tokenized = attribute_type(cursor)?;
            cursor.space();'
mutant dtd-types declarations_have_their_grammar doctype.rt '"ENTITIES", "ENTITY", "NMTOKENS"' '"ENTITY", "NMTOKENS"'
mutant dtd-types-order declarations_have_their_grammar doctype.rt '["IDREFS", "IDREF", "ID",' '["ID", "IDREFS", "IDREF",'
mutant dtd-enumeration declarations_have_their_grammar doctype.rt '} else if cursor.token().len() == 0 {' '} else if cursor.token().len() == 0 && false {'
mutant dtd-notation-names declarations_have_their_grammar doctype.rt '        if is_notation {
            cursor.plain_name()?;
        } else if' '        if'
mutant dtd-notation-space declarations_have_their_grammar doctype.rt '    if is_notation {
        cursor.expect_space(WRONG)?;' '    if is_notation {
        cursor.space();'
mutant dtd-tokenized-cdata values_are_normalized doctype.rt 'if cursor.eat("CDATA") {
        return Ok(false);' 'if cursor.eat("CDATA") {
        return Ok(true);'
mutant dtd-tokenized-list values_are_normalized doctype.rt '        if cursor.eat(name) {
            return Ok(true);' '        if cursor.eat(name) {
            return Ok(false);'
mutant dtd-mixed-star declarations_have_their_grammar doctype.rt 'return if cursor.eat("*") || !has_names {' 'return if cursor.eat("*") || true {'
mutant dtd-model-mixture declarations_have_their_grammar doctype.rt ' || separator != 0 && separator != byte {' ' {'
mutant dtd-model-outer declarations_have_their_grammar doctype.rt 'Some(outer) => separator = outer,' 'Some(_) => separator = b'\''|'\'','
mutant dtd-model-part declarations_have_their_grammar doctype.rt '            wants_part = true;
' '            wants_part = !cursor.starts(")");
'
mutant dtd-ndata-space declarations_have_their_grammar doctype.rt 'if !is_parameter && has_space && cursor.eat("NDATA") {' 'if !is_parameter && cursor.eat("NDATA") {'
mutant dtd-ndata-parameter declarations_have_their_grammar doctype.rt 'if !is_parameter && has_space && cursor.eat("NDATA") {' 'if has_space && cursor.eat("NDATA") {'
mutant dtd-public-system declarations_have_their_grammar doctype.rt 'if !needs_system && !is_next {' 'if !is_next {'
mutant dtd-public-space declarations_have_their_grammar doctype.rt '        if !has_space {
            return Err(cursor.fault(WRONG));
        }
    } else {' '    } else {'
mutant dtd-public-words nothing_outside_of_the_text_is_read doctype.rt 'push_words(&mut id, spaced.as_str());' 'id.push_str(spaced.as_str());'
mutant dtd-subset-end declarations_have_their_grammar doctype.rt '        cursor.expect("]", WRONG)?;
        cursor.space();
' '        cursor.expect("]", WRONG)?;
'
mutant nodes-after an_element_knows_its_place document.rt 'self.at = if after > index { after } else { self.end };' 'self.at = index.saturating_add(1);'
mutant is-namespace an_element_knows_its_place document.rt 'self.name() == name && self.namespace() == namespace' 'self.name() == name'
mutant attribute-namespace an_element_knows_its_place document.rt 'if attribute.name() == name && attribute.namespace() == namespace {' 'if attribute.name() == name {'
mutant declarations an_element_knows_its_place document.rt 'if (field.namespace == XMLNS) == self.declarations {' 'if true {'
mutant namespace-outer an_element_knows_its_place document.rt '            next = binding.outer;
' '            break;
'
mutant namespace-default an_element_knows_its_place document.rt 'if prefix.len() == 0 { Some("") } else { None }' 'Some("")'
mutant text-within an_element_knows_its_place document.rt '        for index in nodes.at..nodes.end {' '        for index in nodes.at..nodes.at.saturating_add(1) {'
mutant descendants-elements an_element_knows_its_place document.rt '                if record.shape == Shape::Element {
                    return Some(Element' '                if true {
                    return Some(Element'
mutant text-ends-at-tag text_is_put_together content.rt '        self.store.end_text(self.parent());
        let Some(symbols)' '        let Some(symbols)'
mutant tag-repeated tags_have_to_be_whole content.rt 'if at(&self.tags, name.whole) == self.tag {' 'if false {'
mutant ns-xmlns-element names_are_in_their_namespaces content.rt '        if symbols.prefix == XMLNS_PREFIX {' '        if false {'
mutant ns-reserved names_are_in_their_namespaces content.rt 'prefix == XMLNS_PREFIX || namespace == XMLNS ||' 'prefix == XMLNS_PREFIX ||'
mutant ns-reserved-prefix names_are_in_their_namespaces content.rt 'prefix == XMLNS_PREFIX || namespace == XMLNS ||' 'namespace == XMLNS ||'
mutant ns-xml names_are_in_their_namespaces content.rt ' || (prefix == XML_PREFIX) != (namespace == XML) {' ' {'
mutant ns-empty names_are_in_their_namespaces content.rt 'if prefix != EMPTY && namespace == EMPTY {' 'if false {'
mutant ns-default-attribute names_are_in_their_namespaces content.rt '            } else if prefix == EMPTY {
                EMPTY
' '            } else if false {
                EMPTY
'
mutant dtd-first-attribute defaults_of_attributes_are_added doctype.rt 'let is_new = !self.is_cut && !self.declared.types.contains_key(&(element, name.whole));' 'let is_new = !self.is_cut;'
mutant dtd-default-specified defaults_of_attributes_are_added content.rt 'if at(&self.tags, default.name.whole) != self.tag {' 'if true {'
mutant dtd-default-binding defaults_of_attributes_are_added doctype.rt 'let namespace = if name.binds().is_some() { store.symbols.id(value.as_str()) }' 'let namespace = if name.binds().is_some() { store.symbols.id("") }'
mutant dtd-attribute-space declarations_have_their_grammar doctype.rt '            if !has_space {
                break;
            }
            let name_at' '            let name_at'
mutant limit-total entities_make_no_more_than_the_limit parse.rt 'self.max_expanded.saturating_add(text.len())' 'self.max_expanded'

[ ${#names[@]} -gt 0 ] || { echo "error: no defect has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/vertebra_test/test.log"; }

# Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:vertebra_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  finder=${finders[i]}
  if grep -E "$finder.*(FAILED|failed)|(FAILED|failed).*$finder" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $finder fails"
  else
    echo "MISSED  $name: the test $finder does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
