"""Keep local builds separate from the personal app and public downloads."""

IDENTITIES = {
    'development': ('io.github.todgeo.CalAhead.dev', 'CalAhead Dev'),
    'public': ('io.github.todgeo.CalAhead', 'CalAhead'),
}


def configure(info, channel):
    if channel not in IDENTITIES:
        raise ValueError('Unknown build channel')
    identifier, name = IDENTITIES[channel]
    info.update(BuildChannel=channel, CFBundleIdentifier=identifier,
                CFBundleName=name, CFBundleDisplayName=name)
    return info
