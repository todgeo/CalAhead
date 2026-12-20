#!/usr/bin/env python3
"""Keep a small native app target in sync with the existing Swift sources."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
objects = {}


def add(object_name, **values):
    key = hashlib.sha256(object_name.encode()).hexdigest()[:24].upper()
    objects[key] = values
    return key


def encode(value, depth=0):
    if isinstance(value, dict):
        return '{\n' + ''.join('\t' * (depth + 1) + json.dumps(k) + ' = ' + encode(v, depth + 1) + ';\n' for k, v in value.items()) + '\t' * depth + '}'
    if isinstance(value, list):
        return '(' + ', '.join(encode(v, depth) for v in value) + ')'
    if isinstance(value, int):
        return str(value)
    return json.dumps(value)


source_files, source_builds = [], []
for file in sorted((ROOT / 'Sources/CalAhead').glob('*.swift')):
    ref = add('source:' + file.name, isa='PBXFileReference', lastKnownFileType='sourcecode.swift', path=file.name, sourceTree='<group>')
    source_files.append(ref)
    source_builds.append(add('compile:' + file.name, isa='PBXBuildFile', fileRef=ref))
sources = add('sources', isa='PBXGroup', path='Sources/CalAhead', sourceTree='<group>', children=source_files)
resource_files, resource_builds = [], []
for name, kind in [('AppIcon.icns', 'image.icns'), ('THIRD-PARTY-NOTICES.txt', 'text')]:
    ref = add('resource:' + name, isa='PBXFileReference', lastKnownFileType=kind, path=name, sourceTree='<group>')
    resource_files.append(ref)
    resource_builds.append(add('copy:' + name, isa='PBXBuildFile', fileRef=ref))
resources = add('resources', isa='PBXGroup', path='Resources', sourceTree='<group>', children=resource_files)
development_config = add('development-xcconfig', isa='PBXFileReference', lastKnownFileType='text.xcconfig', path='Config/development.xcconfig', sourceTree='<group>')
product = add('product', isa='PBXFileReference', explicitFileType='wrapper.application', includeInIndex=0, path='CalAhead Dev.app', sourceTree='BUILT_PRODUCTS_DIR')
products = add('products', isa='PBXGroup', name='Products', sourceTree='<group>', children=[product])
main = add('main', isa='PBXGroup', children=[sources, resources, development_config, products], sourceTree='<group>')
core = add('core-package', isa='XCLocalSwiftPackageReference', relativePath='.')
shortcuts = add('shortcuts-package', isa='XCLocalSwiftPackageReference', relativePath='Vendor/KeyboardShortcuts')
dependencies, frameworks = [], []
for name, package in [('CalAheadCore', core), ('KeyboardShortcuts', shortcuts)]:
    dep = add('dependency:' + name, isa='XCSwiftPackageProductDependency', package=package, productName=name)
    dependencies.append(dep)
    frameworks.append(add('link:' + name, isa='PBXBuildFile', productRef=dep))
phases = [
    add('metadata', isa='PBXShellScriptBuildPhase', buildActionMask=2147483647, files=[], inputPaths=['$(SRCROOT)/Resources/Info.plist', '$(SRCROOT)/scripts/configure_bundle.py', '$(SRCROOT)/scripts/prepare_xcode_build.py'], outputPaths=['$(DERIVED_FILE_DIR)/CalAhead-Info.plist'], runOnlyForDeploymentPostprocessing=0, shellPath='/bin/sh', shellScript='set -eu\n/usr/bin/env python3 "$SRCROOT/scripts/prepare_xcode_build.py" "$CALAHEAD_CHANNEL" "$DERIVED_FILE_DIR/CalAhead-Info.plist"\n', alwaysOutOfDate=1),
    add('compile', isa='PBXSourcesBuildPhase', buildActionMask=2147483647, files=source_builds, runOnlyForDeploymentPostprocessing=0),
    add('link', isa='PBXFrameworksBuildPhase', buildActionMask=2147483647, files=frameworks, runOnlyForDeploymentPostprocessing=0),
    add('copy-resources', isa='PBXResourcesBuildPhase', buildActionMask=2147483647, files=resource_builds, runOnlyForDeploymentPostprocessing=0),
]
settings = dict(ARCHS='arm64', ONLY_ACTIVE_ARCH='YES', SDKROOT='macosx', MACOSX_DEPLOYMENT_TARGET='14.0', SWIFT_VERSION='6.0',
    PRODUCT_NAME='CalAhead Dev', PRODUCT_MODULE_NAME='CalAhead', EXECUTABLE_NAME='CalAhead',
    PRODUCT_BUNDLE_IDENTIFIER='io.github.todgeo.CalAhead.dev', CALAHEAD_CHANNEL='development',
    INFOPLIST_FILE='$(DERIVED_FILE_DIR)/CalAhead-Info.plist', GENERATE_INFOPLIST_FILE='NO',
    LD_RUNPATH_SEARCH_PATHS=['$(inherited)', '@executable_path/../Frameworks'],
    CODE_SIGN_STYLE='Manual', ENABLE_HARDENED_RUNTIME='NO',
    ENABLE_APP_SANDBOX='NO', ENABLE_USER_SCRIPT_SANDBOXING='NO', COMBINE_HIDPI_IMAGES='YES',
    DEBUG_INFORMATION_FORMAT='dwarf-with-dsym', SWIFT_OPTIMIZATION_LEVEL='-Onone',
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG', SKIP_INSTALL='NO')
configs = [add('config:Development', isa='XCBuildConfiguration', name='Development',
               buildSettings=settings, baseConfigurationReference=development_config)]
project_configs = [add('project-config:Development', isa='XCBuildConfiguration', name='Development',
                       buildSettings={'CLANG_ENABLE_MODULES': 'YES'})]
config_list = add('configs', isa='XCConfigurationList', buildConfigurations=configs, defaultConfigurationIsVisible=0, defaultConfigurationName='Development')
project_config_list = add('project-configs', isa='XCConfigurationList', buildConfigurations=project_configs, defaultConfigurationIsVisible=0, defaultConfigurationName='Development')
target = add('target', isa='PBXNativeTarget', buildConfigurationList=config_list, buildPhases=phases, buildRules=[], dependencies=[], name='CalAheadApp', packageProductDependencies=dependencies, productName='CalAhead', productReference=product, productType='com.apple.product-type.application')
project = add('project', isa='PBXProject', attributes={'LastUpgradeCheck': '2700'}, buildConfigurationList=project_config_list, compatibilityVersion='Xcode 14.0', developmentRegion='en', hasScannedForEncodings=0, knownRegions=['en', 'Base'], mainGroup=main, productRefGroup=products, projectDirPath='', projectRoot='', packageReferences=[core, shortcuts], targets=[target])
directory = ROOT / 'CalAhead.xcodeproj'
directory.mkdir(exist_ok=True)
(directory / 'project.pbxproj').write_text('// !$*UTF8*$!\n' + encode({'archiveVersion': 1, 'classes': {}, 'objectVersion': 60, 'objects': objects, 'rootObject': project}) + '\n')
scheme = directory / 'xcshareddata/xcschemes/CalAheadApp.xcscheme'
scheme.parent.mkdir(parents=True, exist_ok=True)
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="CalAhead Dev.app" BlueprintName="CalAheadApp" ReferencedContainer="container:CalAhead.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction>
  <LaunchAction buildConfiguration="Development" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="CalAhead Dev.app" BlueprintName="CalAheadApp" ReferencedContainer="container:CalAhead.xcodeproj"/></BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Development" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"/>
  <AnalyzeAction buildConfiguration="Development"/>
  <ArchiveAction buildConfiguration="Development" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
pin = ROOT / 'Config/local-signing.json'
local_config = ROOT / 'Config/local-signing.xcconfig'
if pin.exists():
    fingerprint = json.loads(pin.read_text())['identitySHA1']
    if len(fingerprint) != 40 or any(c not in '0123456789abcdefABCDEF' for c in fingerprint):
        raise ValueError('Invalid pinned signing fingerprint')
    local_config.write_text('CODE_SIGN_IDENTITY = ' + fingerprint + '\n')
elif local_config.exists():
    local_config.unlink()
print('Updated CalAhead.xcodeproj from the existing sources and local packages.')
