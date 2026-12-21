#!/usr/bin/env python3
from pathlib import Path
import subprocess, tempfile
ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="homey-family-") as d:
 photo = (ROOT/'Homey/Features/MainApp/Views/FamilyMemberEditorView.swift').read_text().split('enum FamilyMemberPhoto {')[1].split('struct FamilyMemberConnectionView:')[0]
 Path(d+'/Photo.swift').write_text('import Foundation\nimport ImageIO\nimport CoreGraphics\nimport UniformTypeIdentifiers\nstruct UIImage { let cgImage: CGImage }\nenum FamilyMemberPhoto {'+photo)
 carousel = (ROOT/'Homey/Features/Chores/ChoresHomeHubView.swift').read_text()
 Path(d+'/Layout.swift').write_text('import Foundation\n'+carousel[carousel.index('nonisolated struct ChoresMemberCardLayout {'):carousel.index('\nprivate struct MemberChoreRow:')])
 files = ["Homey/Features/HomeOnboarding/Models/" + n for n in ["FamilyMemberContracts.swift", "HomeRoles.swift", "HomeMemberDisplay.swift"]]
 files += [d+"/Layout.swift", d+"/Photo.swift", "Tests/FamilyMembersChecks.swift"]
 subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6", "-module-cache-path", d+"/cache", *files, "-o", d+"/checks"], cwd=ROOT, check=True)
 subprocess.run([d+"/checks"], check=True)
