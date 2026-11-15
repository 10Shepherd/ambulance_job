lib.locale()

-- standalone only, permissions use ACE groups
Bridge = lib.load(("bridge.framework.standalone.%s"):format(lib.context))
