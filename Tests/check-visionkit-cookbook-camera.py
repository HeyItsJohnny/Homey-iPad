#!/usr/bin/env python3
"""Native capture/presentation source checks; physical VisionKit UI is a separate acceptance step."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
base=root/'Homey/Features/Meals/Cookbook'
capture=(base/'CookbookCapture.swift').read_text()
view=(base/'CookbookScannerView.swift').read_text()
model=(base/'CookbookScannerModel.swift').read_text()
storage=(base/'CookbookCaptureStorage.swift').read_text()
assert 'VNDocumentCameraViewController()' in capture and 'VNDocumentCameraViewControllerDelegate' in capture
assert 'controller.modalPresentationStyle = .fullScreen' in capture
assert 'controller.overrideUserInterfaceStyle = .dark' in capture
camera_presentation=view.split('.fullScreenCover(isPresented: $camera, onDismiss: captureDismissed) {')[1].split('.sheet(item:')[0]
assert 'Color.black.ignoresSafeArea()' in camera_presentation and '.preferredColorScheme(.dark)' in camera_presentation
for forbidden in ['NavigationStack', '.toolbar', 'Button(', '.overlay', 'safeAreaInset', 'navigationTitle']:
 assert forbidden not in camera_presentation,forbidden
assert camera_presentation.index('Color.black.ignoresSafeArea()') < camera_presentation.index('CookbookDocumentCamera')
for required in ['scan.pageCount','for index in 0..<count','scan.imageOfPage(at: index)','CookbookImageProcessing.prepare(data: data)','withTaskCancellationHandler','coordinator.cancel(); controller.delegate = nil','state.begin()','state.finish()']:
 assert required in capture,required
native=capture[capture.index('struct CookbookDocumentCamera:'):]
for forbidden in ['NavigationStack','UINavigationController','UINavigationBar','navigationItem','subviews','value(forKey','setValue','xmark','Button(','AVCaptureSession','pageCount == 1']:
 assert forbidden not in native,forbidden
assert 'CookbookCapturedScan(pageCount: count, prepare:' in native
assert 'onDismiss: captureDismissed' in view and 'model.captured(captured.scan)' in view
assert 'model.activeRecipeID == captured.id' in view and '.id(cameraID).ignoresSafeArea()' in view
assert 'VNDocumentCameraViewController.isSupported' in view and 'AVCaptureDevice.authorizationStatus' in view and 'AVCaptureDevice.requestAccess' in view
assert 'Camera access is restricted' in view and 'Open Settings' in view and 'Choose Page Photo' in view
assert 'model.cameraCancelled(interrupted: true)' in view and 'model.backgrounded()' in view and 'model.foregrounded()' in view
assert 'maximumPages = 40' in storage and '96 * 1024 * 1024' in storage and '2_400_000' in storage
assert '.completeFileProtection' in storage and '0o700' in storage and '0o600' in storage and 'isExcludedFromBackup = true' in storage
assert 'deinit { discard() }' in storage and 'try? FileManager.default.removeItem' in storage
assert 'thumbnail' not in model and 'var image:' not in storage
assert 'recognizeCurrentPage' in model and 'capturedPages?.remove(file)' in model
assert 'hasUnprocessedPages || discardPending' in model and 'Discard Pages and Finish' in view and 'Skip this page?' in view
assert 'waitingForReviewDismissal' in model and 'onDismiss: { model.reviewDidDismiss() }' in view
assert 'phase = .advancing' in model and 'pageResolved = true' in model and 'hasPendingPages' in model
assert 'savedPageCount > 0 ? .saved : .ready' in model
assert 'notice: scan?.continuation' in model and 'reviewNotice: review.notice' in view
for obsolete in ['CookbookCameraSession.swift','CookbookCameraModel.swift','CookbookCameraView.swift','CookbookCaptureState.swift']:
 assert not (base/obsolete).exists(),obsolete
for path in base.glob('*.swift'):
 assert 'AVCapturePhotoOutput' not in path.read_text() and 'AVCaptureSession' not in path.read_text(),path
for forbidden in ['LazyVGrid','pageCard','batchRunning','15 -','manual entry','Review manually']:
 assert forbidden not in view,forbidden
print('PASS: VisionKit native-only presentation, public delegate, ordered protected spool, capture/editor dismissal gates, sequential queue, explicit skip/discard, continuation review and obsolete-camera removal source checks')
