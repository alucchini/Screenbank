import AppKit
import CoreGraphics
import Testing
@testable import TaggingKit

// MARK: Données personnelles

func found(_ text: String, _ kinds: Set<PIIKind> = Set(PIIKind.allCases)) -> [String] {
    PIIDetector.matches(in: text, kinds: kinds).map { "\($0.kind.rawValue):\(text[$0.range])" }
}

@Test("Les e-mails sont détectés")
func emails() {
    #expect(found("Contact : jean.dupont+test@exemple.fr merci", [.email]) == ["email:jean.dupont+test@exemple.fr"])
}

@Test("Les téléphones français et internationaux sont détectés")
func phones() {
    #expect(found("Appelez le 06 12 34 56 78", [.phone]) == ["phone:06 12 34 56 78"])
    #expect(found("Tel +33 6 12 34 56 78", [.phone]).count == 1)
    #expect(found("+1 (415) 555-0132", [.phone]).count == 1)
}

@Test("Une carte valide (Luhn) est détectée, pas un numéro de commande au hasard")
func cards() {
    #expect(found("Carte 5555 5555 5555 4444", [.card]) == ["card:5555 5555 5555 4444"]) // carte de test valide
    #expect(found("Commande 5555 5555 5555 4445", [.card]).isEmpty) // Luhn faux
    #expect(found("4111-1111-1111-1111").first == "card:4111-1111-1111-1111") // pas pris pour un téléphone
}

@Test("Seuls les types demandés sont cherchés")
func kindsFilter() {
    #expect(found("a@b.fr 06 12 34 56 78", [.phone]).allSatisfy { $0.hasPrefix("phone:") })
    #expect(found("a@b.fr", []).isEmpty)
}

// MARK: OCR

/// Image blanche avec du texte noir dessiné (police système).
func imageWithText(_ lines: [String], size: CGSize = CGSize(width: 1000, height: 600)) throws -> CGImage {
    let context = try #require(CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(.white)
    context.fill(CGRect(origin: .zero, size: size))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    for (index, line) in lines.enumerated() {
        NSAttributedString(string: line, attributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
            .draw(at: CGPoint(x: 40, y: size.height - 100 - CGFloat(index) * 90))
    }
    NSGraphicsContext.current = nil
    return try #require(context.makeImage())
}

@Test("L'OCR lit le français et l'anglais, de haut en bas, et repère l'e-mail")
func ocr() async throws {
    let image = try imageWithText(["Créer un compte", "Welcome back", "Écris à marie@exemple.fr"])
    let result = try await TextRecognizer.recognize(image, piiKinds: [.email])
    #expect(result.lines.map(\.text) == ["Créer un compte", "Welcome back", "Écris à marie@exemple.fr"])
    let region = try #require(result.regions.first)
    #expect(region.kind == .email)
    #expect(region.rect.midY > 200 && region.rect.midY < 300) // 3e ligne, dessinée entre y≈228 et 280 (origine en haut)
    #expect(region.rect.minX > 150) // seulement l'adresse, pas « Écris à »
}

// MARK: Vocabulaire, indices, prompt

@Test("Les clés de tags ont un libellé français")
func labels() {
    #expect(TagVocabulary.label(for: "screenType:paywall") == "Paywall / Abonnement")
    #expect(TagVocabulary.label(for: "component:tabBar") == "Barre d'onglets")
    #expect(TagVocabulary.label(for: "custom:Mode sombre") == "Mode sombre")
    #expect(TagVocabulary.categoryLabel(for: "music") == "Musique")
}

func line(_ text: String, x: Double, y: Double, height: Double = 0.02) -> TextLine {
    TextLine(text: text, box: CGRect(x: x - 0.05, y: y, width: 0.1, height: height))
}

@Test("Les indices de mise en page repèrent barre d'onglets, titre, champs, prix et bouton")
func layoutHints() {
    let lines = [
        line("Abonnement", x: 0.3, y: 0.08, height: 0.04),
        line("Mot de passe", x: 0.3, y: 0.4),
        line("9,99 € par mois", x: 0.5, y: 0.5),
        line("Continuer", x: 0.5, y: 0.8),
        line("Accueil", x: 0.1, y: 0.93), line("Recherche", x: 0.3, y: 0.93),
        line("Bibliothèque", x: 0.7, y: 0.93), line("Profil", x: 0.9, y: 0.93),
    ]
    let hints = LayoutHints.hints(for: lines)
    #expect(hints.count == 5)
    #expect(hints.contains { $0.contains("tab bar") })
    #expect(LayoutHints.hints(for: [line("Logo", x: 0.5, y: 0.5)]).contains { $0.contains("mostly visual") })
}

@Test("Le prompt donne le contexte et reste court")
func prompt() {
    let lines = (0..<200).map { line("Ligne de texte numéro \($0)", x: 0.5, y: Double($0) / 200) }
    let context = ScreenContext(
        appName: "Spotify", appCategory: "music", flowName: "Onboarding", position: 3, count: 7,
        width: 1206, height: 2622, lines: lines)
    let text = TagSuggester.prompt(for: context)
    #expect(text.contains("App: Spotify (music)"))
    #expect(text.contains("screen 3 of 7"))
    #expect(text.contains("[top] Ligne de texte numéro 0"))
    #expect(text.count < 2000)
}
