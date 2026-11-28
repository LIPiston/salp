# Import format fixtures

These minimal synthetic examples contain no real credentials or copied user data.

NyaTerm fields follow the official `version: 1` sample and parser at upstream
commit `8b96df3893f9d704b613866081d06dd0b96c6c3f` (Apache-2.0):

- https://github.com/nyakang/nyaterm/blob/8b96df3893f9d704b613866081d06dd0b96c6c3f/docs-site/static/examples/session-import-sample.json
- https://github.com/nyakang/nyaterm/blob/8b96df3893f9d704b613866081d06dd0b96c6c3f/crates/nyaterm-core/src/session_import/nyaterm_json.rs

WindTerm uses a JSON array of dotted keys in `user.sessions`. The public
WindTerm source repository does not publish its profile serializer at inspected
commit `a8336c1d1e3dd1a981500dae8ef9eb42066de95f`. Field names are corroborated by
its issue examples and NyaTerm's WindTerm reader at the commit above:

- https://github.com/kingToolbox/WindTerm/issues/853 (`session.label`, `user@host`, `groupA>groupB`)
- https://github.com/kingToolbox/WindTerm/issues/2977 (`session.proxy`, `ssh.tunnels`)
- https://github.com/nyakang/nyaterm/blob/8b96df3893f9d704b613866081d06dd0b96c6c3f/crates/nyaterm-core/src/session_import/windterm.rs

These are independently written compatibility fixtures, not full application
exports. In particular, encrypted NyaTerm `.nya` snapshots and WindTerm
`session.autoLogin` ciphertext are not represented as decrypted exports.
