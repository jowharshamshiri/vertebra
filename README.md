# vertebra

Reads XML 1.0 documents with namespaces into a small read-only tree, for programs that take data out of feeds, settings, drawings and the like. A document that is not well formed is
refused, with the line and column of the mistake.

```rattle
use vertebra::XmlError;

/// The titles of a feed.
fn titles(feed: &[u8]) -> Result<Vec<String>, XmlError> {
    let feed = vertebra::parse(feed)?;
    let mut titles = Vec::new();
    for item in feed.root().descendants().filter(|element| element.is("", "item")) {
        if let Some(title) = item.child("", "title") {
            titles.push(title.text());
        }
    }
    Ok(titles)
}

// titles(b"<rss><item><title>Snow &amp; ice</title></item></rss>")? is ["Snow & ice"]
```

- **Nothing outside of the text is ever read:** no file, no address, no external entity, no external DTD. There is no option for it. See
  [What a document may refer to](#what-a-document-may-refer-to) for what a document with an external DTD then lacks.
- **Entities cannot blow up.** What they make is [limited](#limits), so "billion laughs" is refused early.
- **Proved:** every function ends, does not panic, stays in bounds and only allocates, whatever it is given. **Only tested:** that it accepts what the standard does and that
  the tree is right, on 1,868 cases of the W3C's suite. See [What is proved](#what-is-proved).

## More examples

```rattle
// Settings with attributes and defaults.
let settings = vertebra::parse(bytes)?;
let port = settings.root().child("", "server").and_then(|server| server.attribute("port")).unwrap_or("8080");

// The elements of one namespace below the root, whatever prefix they have.
let shapes = drawing.root().descendants().filter(|element| element.namespace() == "http://www.w3.org/2000/svg").count();

// Where a file is wrong, for a person: "shapes.xml: line 3, column 14: the end tag does not match the start tag".
match vertebra::parse(bytes) {
    Ok(drawing) => draw(&drawing),
    Err(error) => println!("shapes.xml: {error}"),
}
```

A namespace is asked for by its name, never by a prefix. `""` is no namespace. An element without a prefix is in the default namespace around it, so in an Atom feed ask for
`child("http://www.w3.org/2005/Atom", "title")`.

## Interface

```rattle
pub fn parse(bytes: &[u8]) -> Result<Document, XmlError>;
pub fn parse_str(text: &str) -> Result<Document, XmlError>;

pub struct Options;                        // Clone, Copy, Debug
impl Options {
    pub fn new() -> Options;
    pub fn max_depth(self, depth: usize) -> Options;
    pub fn max_expanded(self, bytes: usize) -> Options;
    pub fn allow_doctype(self, is_allowed: bool) -> Options;
    pub fn parse(self, bytes: &[u8]) -> Result<Document, XmlError>;
    pub fn parse_str(self, text: &str) -> Result<Document, XmlError>;
}

pub struct Document;
impl Document {
    pub fn root(&self) -> Element<'_>;
    pub fn nodes(&self) -> Nodes<'_>;
    pub fn doctype(&self) -> Option<Doctype<'_>>;
    pub fn text(&self) -> &str;
    pub fn position(&self, at: usize) -> (usize, usize);
}

pub struct Element<'a>;                    // Clone, Copy
impl<'a> Element<'a> {
    pub fn name(self) -> &'a str;
    pub fn namespace(self) -> &'a str;
    pub fn prefix(self) -> &'a str;
    pub fn is(self, namespace: &str, name: &str) -> bool;
    pub fn attribute(self, name: &str) -> Option<&'a str>;
    pub fn attribute_ns(self, namespace: &str, name: &str) -> Option<&'a str>;
    pub fn attributes(self) -> Attributes<'a>;
    pub fn declarations(self) -> Attributes<'a>;
    pub fn namespace_of(self, prefix: &str) -> Option<&'a str>;
    pub fn nodes(self) -> Nodes<'a>;
    pub fn children(self) -> Children<'a>;
    pub fn descendants(self) -> Descendants<'a>;
    pub fn child(self, namespace: &str, name: &str) -> Option<Element<'a>>;
    pub fn text(self) -> String;
    pub fn parent(self) -> Option<Element<'a>>;
    pub fn range(self) -> (usize, usize);
}

pub struct Node<'a>;                       // Clone, Copy
impl<'a> Node<'a> {
    pub fn kind(self) -> Kind<'a>;
    pub fn range(self) -> (usize, usize);
    pub fn parent(self) -> Option<Element<'a>>;
}
pub enum Kind<'a> { Element(Element<'a>), Text(&'a str), Comment(&'a str), Instruction(&'a str, &'a str) }

pub struct Attribute<'a>;                  // Clone, Copy
impl<'a> Attribute<'a> {
    pub fn name(self) -> &'a str;
    pub fn namespace(self) -> &'a str;
    pub fn prefix(self) -> &'a str;
    pub fn value(self) -> &'a str;
    pub fn range(self) -> (usize, usize);
    pub fn is_default(self) -> bool;
}

pub struct Doctype<'a>;                    // Clone, Copy
impl<'a> Doctype<'a> {
    pub fn name(self) -> &'a str;
    pub fn public_id(self) -> Option<&'a str>;
    pub fn system_id(self) -> Option<&'a str>;
}

pub struct Nodes<'a>;                      // Iterator of Node<'a>
pub struct Children<'a>;                   // Iterator of Element<'a>
pub struct Descendants<'a>;                // Iterator of Element<'a>
pub struct Attributes<'a>;                 // Iterator of Attribute<'a>

pub struct XmlError;                       // Clone, Copy, Debug, PartialEq, Eq, Display, std::error::Error
impl XmlError {
    pub fn kind(self) -> XmlErrorKind;
    pub fn offset(self) -> usize;
    pub fn line(self) -> usize;
    pub fn column(self) -> usize;
}
pub enum XmlErrorKind { /* see Errors */ }

pub const MAX_DEPTH: usize = 1000;
pub const MAX_EXPANDED: usize = 1_048_576;
pub const MAX_LENGTH: usize = 536_870_912;
```

## Reading

- **`parse`** takes bytes in UTF-8 or UTF-16. They are UTF-16 if they begin with its byte order mark, or with `<` in it, whether or not a declaration follows. A declaration of another encoding is `UnsupportedEncoding`, and one that
  the bytes contradict is `EncodingMismatch`.
- **`parse_str`** takes text that is decoded already, and does not look at the encoding it declares. So a document in ISO-8859-1, whose bytes are the first 256 characters of Unicode, is read by

  ```rattle
  let text: String = bytes.iter().map(|&byte| byte as char).collect();
  let document = vertebra::parse_str(&text)?;
  ```

- **The version:** `1.0`, `1.1`, `1.7` or any other `1.` with digits is read by the rules of 1.0, as the Fifth Edition has it. So a control character that only XML 1.1 has is refused.

## What the tree has

| Kept | Not kept |
|---|---|
| Elements, text, comments and processing instructions, in order | Whether a text was a CDATA section or a reference: what touches is one text |
| White space between elements, as text. `children` passes over it | White space within tags, which quotes a value had |
| Prefixes as written, and namespace declarations, by `declarations` | What the document type declares, but for what it does |
| The order of attributes, those that the document type adds last | |
| The bytes of `Document::text` where each node and attribute stands | |

- **`Element::text` is all text within the element,** that of elements in it too. In Python's `ElementTree`, `.text` is only what comes before the first child: for that, look at the first of `nodes`.
- **Line ends** are line feeds, and white space in a value is spaces, as the standard has it. A character that is written as a reference, such as `&#10;`, stays.
- **What an entity made** has the range of the reference in the document. For an entity within an entity that is the outer reference.
- **`text` and all ranges** are in UTF-8 and without a byte order mark, whatever was read.

### What it costs to ask

| Function | Time |
|---|---|
| `attribute`, `attribute_ns` | One attribute of the element after another. To read many of an element with many, go over `attributes` once |
| `namespace_of` | One namespace declaration that holds there after another |
| `position` | The length of its line up to there. The lines are found quickly, so asking for each node is cheap, but for a document that is one long line |
| `Element::text` | All that is in the element, each time. Asked at each level of a deep document, that is its length times its depth |
| `child` | One node of the element after another |
| `is`, and comparing names | The length of the names, if they are equally long |
| All others | The same for any document |

## What a document may refer to

| The document | vertebra |
|---|---|
| Names an external DTD, as many SVG files do | Reads it without. **Defaults of attributes that only the DTD has are missing, and nothing says so.** `doctype` tells that there is one |
| `&e;`, declared in the document as text | Puts it in its place, with any elements in it |
| `&e;`, declared as external | `ExternalEntity` |
| `&e;`, not declared, such as `&nbsp;` where XHTML's DTD is named | `UnknownEntity`. No text is left out in silence |
| `%p;` between declarations, declared in the document as text | Reads the declarations in it |
| `%p;`, external or not declared | Passes over it. As the standard has it, entities and attributes that are declared after it then do not count, unless the document is `standalone="yes"` |

## Errors

`offset` is the byte in what was given: for `parse` in its bytes, UTF-16 or not, with a byte order mark counted. `line` and `column` count from 1, a column counts characters, and a byte order
mark is not one. What is wrong within an entity is at the reference to it. In a tag, the place is

- its `<`, if the tag as a whole is wrong: `MismatchedTag`, `UnclosedElement`, `InvalidMarkup`, `TooDeep`;
- the start of the name, if that of an element or attribute is: `InvalidName`, `RepeatedAttribute`, `UnboundPrefix`, `InvalidNamespace`. For an attribute that the document type adds it is the tag's `<`;
- the first character that does not fit, for `InvalidTag`.

An error holds nothing of the document. First the characters of the whole document are looked at, then the first mistake is told.

| `XmlErrorKind` | When |
|---|---|
| `InvalidEncoding` | The bytes are not UTF-8, or not UTF-16 where they begin so |
| `UnsupportedEncoding`, `EncodingMismatch` | Another encoding is declared; UTF-16 is declared and it is UTF-8, or the other way round |
| `InvalidCharacter` | A character that no document may have |
| `InvalidDeclaration`, `MisplacedDeclaration` | `<?xml … ?>` is not as it has to be; it is not at the very start, or an instruction's target is `xml` in other letters |
| `NoRoot`, `OutsideRoot` | There is no element; there is text or a second element outside of the first |
| `UnexpectedEnd`, `UnclosedElement` | The document ends within markup; before an element does, whose place this is |
| `InvalidMarkup` | A `<` that begins nothing |
| `InvalidName` | A name is missing or not allowed, colons among it |
| `InvalidTag`, `MismatchedTag` | A tag is not as it has to be; an end tag of another name |
| `RepeatedAttribute` | One name twice, also by two prefixes of one namespace |
| `MarkupInValue` | `<` in an attribute's value |
| `InvalidComment`, `InvalidInstruction` | `--` in a comment; no white space after an instruction's target |
| `CdataEndInText` | `]]>` in text |
| `InvalidReference` | `&` that begins no reference, or one to a character that may not be |
| `UnknownEntity`, `ExternalEntity`, `UnparsedEntity` | A reference to what is [not in the document](#what-a-document-may-refer-to), or not XML |
| `RecursiveEntity`, `EntityNotWhole` | An entity refers to itself; markup begins in one and does not end there |
| `InvalidDoctype`, `ParameterReference` | A mistake in the document type; `%p;` within a declaration |
| `DoctypeNotAllowed` | There is a document type, against `allow_doctype` |
| `UnboundPrefix`, `InvalidNamespace` | A prefix that is not declared; a declaration that may not be, such as `xmlns:p=""` |
| `TooLong`, `TooDeep`, `TooMuchExpansion` | A limit |

## Limits

| Limit | Error | |
|---|---|---|
| Elements within each other: `MAX_DEPTH`, 1,000 | `TooDeep` | `Options::max_depth`. vertebra does not call itself and needs no limit: it is for programs that go down a tree by calling themselves |
| What entities and defaults of attributes make: `MAX_EXPANDED`, 1 MiB, and as much as the document's length | `TooMuchExpansion` | `Options::max_expanded`. Each reference counts as 16 bytes more, and so does each default for each element that it is for |
| Length: `MAX_LENGTH`, 512 MiB in UTF-8 | `TooLong` | Bound it yourself, by less, before you call |

`Options::allow_doctype(false)` refuses every document with a document type, as SOAP and some other protocols want.

- **Time** grows with the document, times the logarithm of its number of names. Many attributes, many or long namespaces, deep nesting, entities, and comments without an end have been
  tried: `conformance/` times 35 kinds of hard documents.
  On one ordinary machine:

  | Input | Time |
  |---|---|
  | 2.4 MB of text | 7 ms |
  | A feed, 9 MB, 800,000 nodes | 95 ms |
  | 200,000 attributes on one element, 2.1 MB | 66 ms |
  | 200,000 namespaces declared on one element, 3.5 MB | 111 ms |
  | 200,000 elements in each other, each with a namespace of its own, 4.9 MB | 133 ms |
  | 200,000 entities, and as many references to the last, 5.9 MB | 74 ms |

- **Memory,** the most in use while it reads, beside the bytes given: the document once more, and for many small elements or attributes up to 20 times its length: 1.0 times for plain text, 6.4 for the feed above, 14 for `<b/>` again and again, 20 for
  attributes with a namespace each. What entities and defaults make counts as length.
- **Size:** a program that uses it is about 120 KB larger. There are no tables.

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.3.58.

- **Total:** every function, the `Display` of errors among them, ends, does not panic and stays in bounds, whatever it is given, and does nothing beside its result but allocate. That it reads no
  file and no address is part of this. Allocation can still fail when memory runs out.

**Only tested:**

- That what is well formed is accepted, what is not is refused, and the tree is right. `conformance/` runs vertebra on the W3C's
  [XML Conformance Test Suite](https://www.w3.org/XML/Test/) of 2013-09-23:

  | Cases for the Fifth Edition | Number | |
  |---|---|---|
  | Not well formed | 951 | Refused, each for a reason that is written down |
  | Well formed | 917 | Accepted. For 260 the suite has the tree too, and it is the same |
  | Refer to entities that are not in the document | 31 | Refused |
  | Not well formed by way of another file | 66 | No claim: the mistake is mostly in a file that is not read |
  | Have colons that namespaces forbid | 9 | 8 refused. One has them only where they are allowed, and is accepted |
  | In ISO-8859-1 | 1 | Refused |
  | A reader may choose | 27 | |

  583 cases are for XML 1.1 or older editions, and are left out.
- That time grows as said above.

`tools/mutants.sh` breaks vertebra in 153 places, one at a time, and a test fails for each.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report
states. A program built with proofs off has only the tests.

## Standard

[XML 1.0, Fifth Edition](https://www.w3.org/TR/2008/REC-xml-20081126/), and [Namespaces in XML 1.0, Third Edition](https://www.w3.org/TR/2009/REC-xml-names-20091208/). vertebra is what they call a non-validating
processor that does not read external entities. It checks all that they ask of a document's own text to be well formed, the whole of its document type included. Where it differs:

- The limits above.
- UTF-16 with neither a byte order mark nor a declaration is read, if it begins with `<`. The standard calls that a fatal error (§4.3.3).
- A reference to an entity that it does not know, or does not read, is an error, even where the standard lets a processor pass over it.
- In the text of a parameter entity, conditional sections (`<![INCLUDE[`) and references within a declaration are refused. The standard lets them be there, though not in the document itself.

## What it does not do

- **Validation:** a document is not compared with its DTD. Nor is the root's name with that of the document type.
- **Making a document safe.** What it reads may hold scripts, addresses and anything else.
- **Writing XML,** changing a tree, XPath, XML 1.1, documents without namespaces, documents larger than memory.
- **Acting on `xml:space`, `xml:lang`, `xml:base` or `xml:id`:** they are attributes like others, in the namespace `http://www.w3.org/XML/1998/namespace`.

## Licence

Apache-2.0. The W3C's test files are no part of this repository: `conformance/run.sh` fetches them.
