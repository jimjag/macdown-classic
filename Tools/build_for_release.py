#!/usr/bin/env python
# -*- coding: utf-8 -*-

from __future__ import print_function

import os
import shutil

from xml.etree import ElementTree

from macdown_utils import ROOT_DIR, XCODEBUILD, execute


try:
    input = raw_input
except NameError:   # Python 3 does not have raw_input.
    pass


CODESIGN = '/usr/bin/codesign'
DITTO = '/usr/bin/ditto'
OSASCRIPT = '/usr/bin/osascript'

BUILD_DIR = os.path.join(ROOT_DIR, 'Build')
APP_NAME = 'MacDown Classic.app'
ZIP_NAME = 'MacDown Classic.app.zip'
TOOL_PATH = os.path.join(
    APP_NAME, 'Contents', 'SharedSupport', 'bin', 'macdown-classic',
)


def print_value(key, value):
    print('{key}:\n{value}\n'.format(key=key, value=value))


def main():
    print('Pre-build cleaning...')
    if os.path.exists(BUILD_DIR):
        try:
            shutil.rmtree(BUILD_DIR)
        except OSError:
            pass
    if not os.path.exists(BUILD_DIR):
        os.mkdir(BUILD_DIR)
    execute(
        XCODEBUILD, 'clean', '-workspace', 'MacDown.xcworkspace',
        '-scheme', 'MacDown',
    )

    print('Running external scripts...')
    os.chdir(os.path.join(ROOT_DIR, 'Dependency', 'peg-markdown-highlight'))
    execute('make')

    print('Building application archive...')
    os.chdir(BUILD_DIR)
    archive_path = os.path.join(BUILD_DIR, 'MacDown.xcarchive')
    execute(
        XCODEBUILD, 'archive', '-workspace', '../MacDown.xcworkspace',
        '-scheme', 'MacDown', '-archivePath', archive_path,
    )

    print('Exporting application bundle...')
    source_app_path = os.path.join(
        archive_path, 'Products', 'Applications', APP_NAME,
    )
    shutil.copytree(source_app_path, APP_NAME)

    print('Signing application bundle...')
    # The tool must be signed first, because the app signature covers it.
    for path in (TOOL_PATH, APP_NAME):
        execute(CODESIGN, '--force', '--sign', '-', path)
    execute(CODESIGN, '--verify', '--deep', '--strict', APP_NAME)

    # Zip.
    execute(DITTO, '-c', '-k', '--sequesterRsrc', '--keepParent', APP_NAME,
            ZIP_NAME)

    input(
        'Build finished. Press Return to display bundle information and '
        'reveal ZIP archive.'
    )

    print()
    print_value('Archive size', os.path.getsize(ZIP_NAME))

    with open(os.path.join(APP_NAME, 'Contents', 'Info.plist')) as plist:
        tree = ElementTree.parse(plist)
        root = tree.getroot()
        for infodict in root:
            has_key = None
            for child in infodict:
                if has_key == 'CFBundleVersion':
                    bundle_version = child.text
                    has_key = None
                elif has_key == 'CFBundleShortVersionString':
                    short_version = child.text
                    has_key = None
                elif child.tag == 'key':
                    has_key = child.text
    print_value('Bundle version', bundle_version)
    print_value('Short version', short_version)

    script = 'tell application "Finder" to reveal POSIX file "{zip}"'.format(
        zip=os.path.abspath(ZIP_NAME)
    )
    execute(OSASCRIPT, '-e', script)


if __name__ == '__main__':
    main()
