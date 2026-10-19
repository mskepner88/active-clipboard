#!/usr/bin/env python3
"""Write the Xcode project and a simple app icon. Run from anywhere."""

import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT / "ActiveClipboardSnippets.xcodeproj"


def png(path: Path, size: int = 1024) -> None:
    teal = (15, 110, 107, 255)
    paper = (246, 243, 236, 255)

    def pixel(x: int, y: int):
        # Cream clipboard on a teal field, with a small clip at the top.
        margin = int(size * 0.22)
        top = int(size * 0.28)
        bottom = size - margin
        left, right = margin, size - margin
        clip_left = int(size * 0.40)
        clip_right = int(size * 0.60)
        clip_top = int(size * 0.20)
        clip_bottom = int(size * 0.34)
        if left <= x <= right and top <= y <= bottom:
            line_y1 = int(size * 0.48)
            line_y2 = int(size * 0.58)
            line_left = int(size * 0.34)
            line_right = int(size * 0.66)
            line2_right = int(size * 0.56)
            if line_y1 <= y <= line_y1 + int(size * 0.025) and line_left <= x <= line_right:
                return teal
            if line_y2 <= y <= line_y2 + int(size * 0.025) and line_left <= x <= line2_right:
                return teal
            return paper
        if clip_left <= x <= clip_right and clip_top <= y <= clip_bottom:
            return paper
        return teal

    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            raw.extend(pixel(x, y))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    data += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


class Ids:
    def __init__(self) -> None:
        self.n = 0

    def __call__(self) -> str:
        self.n += 1
        return f"A1{self.n:022X}"


def main() -> None:
    png(ROOT / "App" / "Assets.xcassets" / "AppIcon.appiconset" / "icon-1024.png")
    ids = Ids()
    project_id = ids()
    app_id = ids()
    key_id = ids()
    test_id = ids()
    project_list = ids()
    app_list = ids()
    key_list = ids()
    test_list = ids()
    configs = {name: ids() for name in (
        "projD", "projR", "appD", "appR", "keyD", "keyR", "testD", "testR"
    )}
    package_ref = ids()
    product_core = ids()
    product_kit = ids()
    proxy = ids()
    dependency = ids()
    app_proxy = ids()
    app_dependency = ids()

    app_sources = [
        "App/SnippetsApp.swift",
        "App/LibraryModel.swift",
        "App/ExchangeDocument.swift",
        "App/RootView.swift",
        "App/SnippetEditor.swift",
        "App/PackEditor.swift",
        "App/SettingsSupportView.swift",
        "Shared/AppGroupDirectory.swift",
    ]
    key_sources = [
        "Keyboard/KeyboardViewController.swift",
        "Keyboard/KeyboardRootView.swift",
        "Shared/AppGroupDirectory.swift",
    ]
    test_sources = ["SnippetsKitTests/SnippetsKitTests.swift"]
    app_resources = [
        "App/Assets.xcassets",
        "App/PrivacyInfo.xcprivacy",
    ]
    key_resources = ["Keyboard/PrivacyInfo.xcprivacy"]
    extras = [
        "App/Info.plist",
        "App/ActiveClipboardSnippets.entitlements",
        "Keyboard/Info.plist",
        "Keyboard/SnippetsKeyboard.entitlements",
    ]

    file_refs = {}
    for path in app_sources + key_sources + test_sources + app_resources + key_resources + extras:
        file_refs[path] = ids()

    def file_type(path: str) -> str:
        if path.endswith(".swift"):
            return "sourcecode.swift"
        if path.endswith(".plist") or path.endswith(".entitlements"):
            return "text.plist.xml"
        if path.endswith(".xcprivacy"):
            return "text.xml"
        if path.endswith(".xcassets"):
            return "folder.assetcatalog"
        return "text"

    app_product = ids()
    key_product = ids()
    test_product = ids()

    build_files = []

    def add_build(file_id: str, phase: str) -> str:
        build_id = ids()
        build_files.append((build_id, file_id, phase, None))
        return build_id

    app_source_builds = [add_build(file_refs[p], "src") for p in app_sources]
    key_source_builds = [add_build(file_refs[p], "src") for p in key_sources]
    test_source_builds = [add_build(file_refs[p], "src") for p in test_sources]
    app_resource_builds = [add_build(file_refs[p], "res") for p in app_resources]
    key_resource_builds = [add_build(file_refs[p], "res") for p in key_resources]

    def add_product_build(product: str) -> str:
        build_id = ids()
        build_files.append((build_id, None, "fw", product))
        return build_id

    app_fw = [add_product_build(product_core), add_product_build(product_kit)]
    key_fw = [add_product_build(product_core), add_product_build(product_kit)]
    test_fw = [add_product_build(product_core), add_product_build(product_kit)]
    embed_file = ids()

    app_sources_phase = ids()
    app_fw_phase = ids()
    app_res_phase = ids()
    app_embed_phase = ids()
    key_sources_phase = ids()
    key_fw_phase = ids()
    key_res_phase = ids()
    test_sources_phase = ids()
    test_fw_phase = ids()
    test_res_phase = ids()

    root_group = ids()
    app_group = ids()
    key_group = ids()
    shared_group = ids()
    test_group = ids()
    products_group = ids()

    def q(text: str) -> str:
        if any(ch in text for ch in " /"):
            return f'"{text}"'
        return text

    lines = []
    w = lines.append
    w("// !$*UTF8*$!")
    w("{")
    w("\tarchiveVersion = 1;")
    w("\tclasses = {};")
    w("\tobjectVersion = 56;")
    w("\tobjects = {")
    w("/* Begin PBXBuildFile section */")
    for build_id, file_id, _phase, product in build_files:
        if product:
            w(f"\t\t{build_id} /* package */ = {{isa = PBXBuildFile; productRef = {product}; }};")
        else:
            w(f"\t\t{build_id} /* file */ = {{isa = PBXBuildFile; fileRef = {file_id}; }};")
    w(f"\t\t{embed_file} /* SnippetsKeyboard.appex in Embed */ = {{isa = PBXBuildFile; fileRef = {key_product}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};")
    w("/* End PBXBuildFile section */")

    w("/* Begin PBXContainerItemProxy section */")
    w(f"\t\t{proxy} /* PBXContainerItemProxy */ = {{")
    w("\t\t\tisa = PBXContainerItemProxy;")
    w(f"\t\t\tcontainerPortal = {project_id} /* Project object */;")
    w("\t\t\tproxyType = 1;")
    w(f"\t\t\tremoteGlobalIDString = {key_id};")
    w("\t\t\tremoteInfo = SnippetsKeyboard;")
    w("\t\t};")
    w(f"\t\t{app_proxy} /* PBXContainerItemProxy */ = {{")
    w("\t\t\tisa = PBXContainerItemProxy;")
    w(f"\t\t\tcontainerPortal = {project_id} /* Project object */;")
    w("\t\t\tproxyType = 1;")
    w(f"\t\t\tremoteGlobalIDString = {app_id};")
    w("\t\t\tremoteInfo = ActiveClipboardSnippets;")
    w("\t\t};")
    w("/* End PBXContainerItemProxy section */")

    w("/* Begin PBXCopyFilesBuildPhase section */")
    w(f"\t\t{app_embed_phase} /* Embed Foundation Extensions */ = {{")
    w("\t\t\tisa = PBXCopyFilesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tdstPath = \"\";")
    w("\t\t\tdstSubfolderSpec = 13;")
    w("\t\t\tfiles = (")
    w(f"\t\t\t\t{embed_file} /* SnippetsKeyboard.appex in Embed */,")
    w("\t\t\t);")
    w("\t\t\tname = \"Embed Foundation Extensions\";")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("/* End PBXCopyFilesBuildPhase section */")

    w("/* Begin PBXFileReference section */")
    for path, file_id in file_refs.items():
        name = Path(path).name
        w(f"\t\t{file_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type(path)}; path = {q(name)}; sourceTree = \"<group>\"; }};")
    w(f"\t\t{app_product} /* ActiveClipboardSnippets.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ActiveClipboardSnippets.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w(f"\t\t{key_product} /* SnippetsKeyboard.appex */ = {{isa = PBXFileReference; explicitFileType = wrapper.app-extension; includeInIndex = 0; path = SnippetsKeyboard.appex; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w(f"\t\t{test_product} /* ActiveClipboardSnippetsTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = ActiveClipboardSnippetsTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w("/* End PBXFileReference section */")

    def phase(phase_id, isa, name, files):
        w(f"\t\t{phase_id} /* {name} */ = {{")
        w(f"\t\t\tisa = {isa};")
        w("\t\t\tbuildActionMask = 2147483647;")
        w("\t\t\tfiles = (")
        for file_id in files:
            w(f"\t\t\t\t{file_id},")
        w("\t\t\t);")
        w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        w("\t\t};")

    w("/* Begin PBXFrameworksBuildPhase section */")
    phase(app_fw_phase, "PBXFrameworksBuildPhase", "Frameworks", app_fw)
    phase(key_fw_phase, "PBXFrameworksBuildPhase", "Frameworks", key_fw)
    phase(test_fw_phase, "PBXFrameworksBuildPhase", "Frameworks", test_fw)
    w("/* End PBXFrameworksBuildPhase section */")

    def group(group_id, name, path, children):
        w(f"\t\t{group_id} /* {name} */ = {{")
        w("\t\t\tisa = PBXGroup;")
        w("\t\t\tchildren = (")
        for child in children:
            w(f"\t\t\t\t{child},")
        w("\t\t\t);")
        if path:
            w(f"\t\t\tpath = {q(path)};")
        w("\t\t\tsourceTree = \"<group>\";")
        w("\t\t};")

    w("/* Begin PBXGroup section */")
    group(app_group, "App", "App", [file_refs[p] for p in [
        "App/SnippetsApp.swift", "App/LibraryModel.swift", "App/ExchangeDocument.swift",
        "App/RootView.swift", "App/SnippetEditor.swift", "App/PackEditor.swift",
        "App/SettingsSupportView.swift", "App/Info.plist", "App/ActiveClipboardSnippets.entitlements",
        "App/Assets.xcassets", "App/PrivacyInfo.xcprivacy",
    ]])
    group(key_group, "Keyboard", "Keyboard", [file_refs[p] for p in [
        "Keyboard/KeyboardViewController.swift", "Keyboard/KeyboardRootView.swift",
        "Keyboard/Info.plist", "Keyboard/SnippetsKeyboard.entitlements", "Keyboard/PrivacyInfo.xcprivacy",
    ]])
    group(shared_group, "Shared", "Shared", [file_refs["Shared/AppGroupDirectory.swift"]])
    group(test_group, "SnippetsKitTests", "SnippetsKitTests", [file_refs["SnippetsKitTests/SnippetsKitTests.swift"]])
    group(products_group, "Products", None, [app_product, key_product, test_product])
    group(root_group, "root", None, [app_group, key_group, shared_group, test_group, products_group])
    w("/* End PBXGroup section */")

    def target(target_id, name, product_name, product_type, product_ref, phases, deps, package_deps, list_id):
        w(f"\t\t{target_id} /* {name} */ = {{")
        w("\t\t\tisa = PBXNativeTarget;")
        w(f"\t\t\tbuildConfigurationList = {list_id};")
        w("\t\t\tbuildPhases = (")
        for phase_id in phases:
            w(f"\t\t\t\t{phase_id},")
        w("\t\t\t);")
        w("\t\t\tbuildRules = ();")
        w("\t\t\tdependencies = (")
        for dep in deps:
            w(f"\t\t\t\t{dep},")
        w("\t\t\t);")
        w(f"\t\t\tname = {q(name)};")
        w("\t\t\tpackageProductDependencies = (")
        for dep in package_deps:
            w(f"\t\t\t\t{dep},")
        w("\t\t\t);")
        w(f"\t\t\tproductName = {q(product_name)};")
        w(f"\t\t\tproductReference = {product_ref};")
        w(f"\t\t\tproductType = \"{product_type}\";")
        w("\t\t};")

    w("/* Begin PBXNativeTarget section */")
    target(app_id, "ActiveClipboardSnippets", "ActiveClipboardSnippets", "com.apple.product-type.application", app_product,
           [app_sources_phase, app_fw_phase, app_res_phase, app_embed_phase], [dependency], [product_core, product_kit], app_list)
    target(key_id, "SnippetsKeyboard", "SnippetsKeyboard", "com.apple.product-type.app-extension", key_product,
           [key_sources_phase, key_fw_phase, key_res_phase], [], [product_core, product_kit], key_list)
    target(test_id, "ActiveClipboardSnippetsTests", "ActiveClipboardSnippetsTests", "com.apple.product-type.bundle.unit-test", test_product,
           [test_sources_phase, test_fw_phase, test_res_phase], [app_dependency], [product_core, product_kit], test_list)
    w("/* End PBXNativeTarget section */")

    w("/* Begin PBXProject section */")
    w(f"\t\t{project_id} /* Project object */ = {{")
    w("\t\t\tisa = PBXProject;")
    w("\t\t\tattributes = {")
    w("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
    w("\t\t\t\tLastUpgradeCheck = 1500;")
    w("\t\t\t\tTargetAttributes = {")
    w(f"\t\t\t\t\t{app_id} = {{CreatedOnToolsVersion = 15.0; }};")
    w(f"\t\t\t\t\t{key_id} = {{CreatedOnToolsVersion = 15.0; }};")
    w(f"\t\t\t\t\t{test_id} = {{CreatedOnToolsVersion = 15.0; TestTargetID = {app_id}; }};")
    w("\t\t\t\t};")
    w("\t\t\t};")
    w(f"\t\t\tbuildConfigurationList = {project_list};")
    w("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
    w("\t\t\tdevelopmentRegion = en;")
    w("\t\t\thasScannedForEncodings = 0;")
    w("\t\t\tknownRegions = (en, Base);")
    w(f"\t\t\tmainGroup = {root_group};")
    w("\t\t\tpackageReferences = (")
    w(f"\t\t\t\t{package_ref} /* XCLocalSwiftPackageReference \"../..\" */,")
    w("\t\t\t);")
    w(f"\t\t\tproductRefGroup = {products_group};")
    w("\t\t\tprojectDirPath = \"\";")
    w("\t\t\tprojectRoot = \"\";")
    w("\t\t\ttargets = (")
    w(f"\t\t\t\t{app_id} /* ActiveClipboardSnippets */,")
    w(f"\t\t\t\t{key_id} /* SnippetsKeyboard */,")
    w(f"\t\t\t\t{test_id} /* ActiveClipboardSnippetsTests */,")
    w("\t\t\t);")
    w("\t\t};")
    w("/* End PBXProject section */")

    w("/* Begin PBXResourcesBuildPhase section */")
    phase(app_res_phase, "PBXResourcesBuildPhase", "Resources", app_resource_builds)
    phase(key_res_phase, "PBXResourcesBuildPhase", "Resources", key_resource_builds)
    phase(test_res_phase, "PBXResourcesBuildPhase", "Resources", [])
    w("/* End PBXResourcesBuildPhase section */")

    w("/* Begin PBXSourcesBuildPhase section */")
    phase(app_sources_phase, "PBXSourcesBuildPhase", "Sources", app_source_builds)
    phase(key_sources_phase, "PBXSourcesBuildPhase", "Sources", key_source_builds)
    phase(test_sources_phase, "PBXSourcesBuildPhase", "Sources", test_source_builds)
    w("/* End PBXSourcesBuildPhase section */")

    w("/* Begin PBXTargetDependency section */")
    w(f"\t\t{dependency} /* PBXTargetDependency */ = {{")
    w("\t\t\tisa = PBXTargetDependency;")
    w(f"\t\t\ttarget = {key_id} /* SnippetsKeyboard */;")
    w(f"\t\t\ttargetProxy = {proxy} /* PBXContainerItemProxy */;")
    w("\t\t};")
    w(f"\t\t{app_dependency} /* PBXTargetDependency */ = {{")
    w("\t\t\tisa = PBXTargetDependency;")
    w(f"\t\t\ttarget = {app_id} /* ActiveClipboardSnippets */;")
    w(f"\t\t\ttargetProxy = {app_proxy} /* PBXContainerItemProxy */;")
    w("\t\t};")
    w("/* End PBXTargetDependency section */")

    common = """
				CLANG_ENABLE_OBJC_WEAK = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_NS_ASSERTIONS = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 5.0;
"""
    common_release = """
				CLANG_ENABLE_OBJC_WEAK = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_VERSION = 5.0;
				VALIDATE_PRODUCT = YES;
"""

    def config(config_id, name, body):
        w(f"\t\t{config_id} /* {name} */ = {{")
        w("\t\t\tisa = XCBuildConfiguration;")
        w("\t\t\tbuildSettings = {")
        w(body.rstrip())
        w("\t\t\t};")
        w(f"\t\t\tname = {name};")
        w("\t\t};")

    w("/* Begin XCBuildConfiguration section */")
    config(configs["projD"], "Debug", common + """
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
""")
    config(configs["projR"], "Release", common_release + """
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				MTL_ENABLE_DEBUG_INFO = NO;
""")
    app_settings = """
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = App/ActiveClipboardSnippets.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = App/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Active Clipboard Keyboard";
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.skeptacularapps.ActiveClipboard.Snippets;
				PRODUCT_NAME = ActiveClipboardSnippets;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				SUPPORTS_MACCATALYST = NO;
				TARGETED_DEVICE_FAMILY = 1;
"""
    key_settings = """
				CODE_SIGN_ENTITLEMENTS = Keyboard/SnippetsKeyboard.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = Keyboard/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Active Clipboard Keyboard";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.skeptacularapps.ActiveClipboard.Snippets.Keyboard;
				PRODUCT_NAME = SnippetsKeyboard;
				SKIP_INSTALL = YES;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				SUPPORTS_MACCATALYST = NO;
				TARGETED_DEVICE_FAMILY = 1;
"""
    test_settings = """
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.skeptacularapps.ActiveClipboard.Snippets.tests;
				PRODUCT_NAME = ActiveClipboardSnippetsTests;
				SDKROOT = iphoneos;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/ActiveClipboardSnippets.app/ActiveClipboardSnippets";
"""
    config(configs["appD"], "Debug", common + app_settings)
    config(configs["appR"], "Release", common_release + app_settings)
    config(configs["keyD"], "Debug", common + key_settings)
    config(configs["keyR"], "Release", common_release + key_settings)
    config(configs["testD"], "Debug", common + test_settings)
    config(configs["testR"], "Release", common_release + test_settings)
    w("/* End XCBuildConfiguration section */")

    def config_list(list_id, debug, release):
        w(f"\t\t{list_id} /* Build configuration list */ = {{")
        w("\t\t\tisa = XCConfigurationList;")
        w("\t\t\tbuildConfigurations = (")
        w(f"\t\t\t\t{debug} /* Debug */,")
        w(f"\t\t\t\t{release} /* Release */,")
        w("\t\t\t);")
        w("\t\t\tdefaultConfigurationIsVisible = 0;")
        w("\t\t\tdefaultConfigurationName = Release;")
        w("\t\t};")

    w("/* Begin XCConfigurationList section */")
    config_list(project_list, configs["projD"], configs["projR"])
    config_list(app_list, configs["appD"], configs["appR"])
    config_list(key_list, configs["keyD"], configs["keyR"])
    config_list(test_list, configs["testD"], configs["testR"])
    w("/* End XCConfigurationList section */")

    w("/* Begin XCLocalSwiftPackageReference section */")
    w(f"\t\t{package_ref} /* XCLocalSwiftPackageReference \"../..\" */ = {{")
    w("\t\t\tisa = XCLocalSwiftPackageReference;")
    w("\t\t\trelativePath = \"../..\";")
    w("\t\t};")
    w("/* End XCLocalSwiftPackageReference section */")

    w("/* Begin XCSwiftPackageProductDependency section */")
    for product, name in ((product_core, "ActiveClipboardCore"), (product_kit, "ActiveClipboardSnippetsKit")):
        w(f"\t\t{product} /* {name} */ = {{")
        w("\t\t\tisa = XCSwiftPackageProductDependency;")
        w(f"\t\t\tpackage = {package_ref} /* XCLocalSwiftPackageReference \"../..\" */;")
        w(f"\t\t\tproductName = {name};")
        w("\t\t};")
    w("/* End XCSwiftPackageProductDependency section */")

    w("\t};")
    w(f"\trootObject = {project_id} /* Project object */;")
    w("}")

    PROJECT.mkdir(parents=True, exist_ok=True)
    (PROJECT / "project.pbxproj").write_text("\n".join(lines) + "\n")

    scheme_dir = PROJECT / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1500"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_id}"
               BuildableName = "ActiveClipboardSnippets.app"
               BlueprintName = "ActiveClipboardSnippets"
               ReferencedContainer = "container:ActiveClipboardSnippets.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "NO"
            buildForProfiling = "NO"
            buildForArchiving = "NO"
            buildForAnalyzing = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_id}"
               BuildableName = "ActiveClipboardSnippetsTests.xctest"
               BlueprintName = "ActiveClipboardSnippetsTests"
               ReferencedContainer = "container:ActiveClipboardSnippets.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_id}"
               BuildableName = "ActiveClipboardSnippetsTests.xctest"
               BlueprintName = "ActiveClipboardSnippetsTests"
               ReferencedContainer = "container:ActiveClipboardSnippets.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_id}"
            BuildableName = "ActiveClipboardSnippets.app"
            BlueprintName = "ActiveClipboardSnippets"
            ReferencedContainer = "container:ActiveClipboardSnippets.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_id}"
            BuildableName = "ActiveClipboardSnippets.app"
            BlueprintName = "ActiveClipboardSnippets"
            ReferencedContainer = "container:ActiveClipboardSnippets.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (scheme_dir / "ActiveClipboardSnippets.xcscheme").write_text(scheme)
    print(f"Wrote {PROJECT / 'project.pbxproj'}")


if __name__ == "__main__":
    main()
