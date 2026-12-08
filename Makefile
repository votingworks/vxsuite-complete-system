checkout:
	git pull --rebase
	git submodule update --init

clean:
	git clean -dfx
	git submodule foreach git clean -dfx

shellcheck:
	{ git ls-files '*.sh'; git grep -lE '^#![[:space:]]*/(usr/)?bin/(env[[:space:]]+)?(ba|da)?sh([[:space:]]|$$)' -- ':!*.sh'; } | xargs shellcheck
