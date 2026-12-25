# Conformance

`run.sh` runs vertebra on the W3C's [XML Conformance Test Suite](https://www.w3.org/XML/Test/) of 2013-09-23, and fails if a case gives another result than `expected.txt` has for it or
than the suite allows. Then it times vertebra on 35 kinds of hard documents, and fails if ten times the length takes much more than ten times as long. It needs an installed Rattle toolchain 0.3.58.

| File | Cases | From |
|---|---|---|
| `xmlts20130923.tar.gz`, SHA-256 `9b61db9f5dbffa545f4b8d78422167083a8568c59bd1129f94138f936cf6fc1f` | 2,585, of which 2,002 are for the Fifth Edition of XML 1.0 | https://www.w3.org/XML/Test/xmlts20130923.tar.gz |

**The archive is not in this repository.** James Clark lets his part of the suite be passed on only as he packed it, IBM reserves all rights in its part, and no licence was found for the whole. So
`run.sh` fetches the archive from the W3C, once, and checks it. `expected.txt` has only the names of the cases and vertebra's own results.

After a change of the results, `run.sh --results` writes `expected.txt` anew. Read the difference before you commit it.

None of this folder is part of the can.
