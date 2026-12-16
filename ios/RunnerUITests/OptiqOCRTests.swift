import XCTest

final class OptiqOCRTests: XCTestCase {
  func testImportedPhotoRecognizesTextAndReopensSearchablePDF() {
    let expectedText = "OPTIQ OCR SAMPLE 4827"
    let app = XCUIApplication()
    app.launch()

    let importImage = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Import image")).firstMatch
    XCTAssertTrue(importImage.waitForExistence(timeout: 60))
    let pdfs = app.descendants(matching: .any).matching(NSPredicate(
      format: "label BEGINSWITH %@ AND label CONTAINS %@", expectedText + "_", ".pdf"
    ))
    let existingLabels = Set(pdfs.allElementsBoundByIndex.map(\.label))
    importImage.tap()

    // Import the sample as the most recent photo before running.
    let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH %@", "Photo,")).firstMatch
    guard photo.waitForExistence(timeout: 75) else {
      return XCTFail("The photo picker did not show the sample.\n\(app.debugDescription)")
    }
    photo.tap()

    let save = app.buttons["Save PDF"]
    XCTAssertTrue(save.waitForExistence(timeout: 60), app.debugDescription)
    XCTAssertEqual(app.textFields.firstMatch.value as? String, expectedText)
    let searchable = app.switches.matching(NSPredicate(
      format: "label CONTAINS %@", "Add searchable text"
    )).firstMatch
    for _ in 0..<5 {
      if searchable.exists && searchable.isHittable { break }
      app.swipeUp()
    }
    guard searchable.exists && searchable.isHittable else {
      return XCTFail("The searchable PDF option was not available for the sample.")
    }
    searchable.tap()
    guard save.isHittable else { return XCTFail("Save PDF is not available.") }
    save.tap()

    let newPDF = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
      pdfs.allElementsBoundByIndex.contains { !existingLabels.contains($0.label) }
    }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [newPDF], timeout: 30), .completed, app.debugDescription)
    guard let savedLabel = pdfs.allElementsBoundByIndex.map(\.label).first(where: { !existingLabels.contains($0) }) else {
      return XCTFail("The newly saved PDF was not listed.")
    }
    app.terminate()
    app.launch()
    let restoredPDF = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@", savedLabel)).firstMatch
    XCTAssertTrue(restoredPDF.waitForExistence(timeout: 60),
                  "The saved document should persist across launches.")
    restoredPDF.tap()
    let scanPage = app.images.matching(NSPredicate(format: "label == %@", "Page 1 of 2")).firstMatch
    XCTAssertTrue(scanPage.waitForExistence(timeout: 30), "The saved scan should render as page one.")
    let nextPage = app.buttons["Next page"]
    guard nextPage.waitForExistence(timeout: 10), nextPage.isHittable else {
      return XCTFail("The transcript page was not reachable.")
    }
    nextPage.tap()
    let transcriptPage = app.images.matching(NSPredicate(format: "label == %@", "Page 2 of 2")).firstMatch
    XCTAssertTrue(transcriptPage.waitForExistence(timeout: 30), "The saved transcript page should render.")
  }
}
