"""Keep local builds separate from the original personal app."""


def configure(info, channel):
    if channel != 'development':
        raise ValueError('Only development builds are supported')
    info.update(BuildChannel=channel,
                CFBundleIdentifier='io.github.todgeo.CalAhead.dev',
                CFBundleName='CalAhead Dev', CFBundleDisplayName='CalAhead Dev')
    return info
