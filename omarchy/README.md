These files are Omarchy's own, unchanged from its release 4.6.3 (`470ba00c2`), under the licence beside them. They read the agents' files. Omarchy has since rewritten them in another language, so the plugin brings the ones it was made and tested with.

`bin/usage-scan` runs only their reading parts, in a sandbox without internet. The parts that sign in and ask for limits are there because the files are unchanged, but never run.

To compare them, in a checkout of [Omarchy](https://github.com/omacom/omarchy): `git show v4.6.3:shell/plugins/agents/collectors.py | diff - <this folder>/shell/plugins/agents/collectors.py`
