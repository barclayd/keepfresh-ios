import Models
import Testing

struct DisplayNameTests {
    @Test(arguments: [
        ("Tesco Miniature Potatoes 750G", "Tesco", "Miniature Potatoes"),
        ("Tesco Baking Sweet Potatoes 2 Pack", "Tesco", "Baking Sweet Potatoes"),
        ("63. Tesco Brown Onions 1.25Kg", "Tesco", "Brown Onions"),
        ("Yeo Valley Natural Yogurt 4 x 110g", "Yeo Valley", "Natural Yogurt"),
        ("Cheddar | Multi", nil, "Cheddar"),
        ("Beef Lasagne (Serves 6) 1.5kg", nil, "Beef Lasagne"),
        ("Organic Oats (Flahavan's) 1kg", "Flahavan's", "Organic Oats"),
        ("Ben &amp; Jerry's &quot;Phish Food&quot;", nil, "Ben & Jerry's \"Phish Food\""),
    ])
    func removesNoise(name: String, brand: String?, expected: String) {
        #expect(DisplayName.tidy(name, brand: brand) == expected)
    }

    @Test func keepsWordsThatOnlyStartLikeTheBrand() {
        #expect(DisplayName.tidy("Coopers Pale Ale", brand: "Coop") == "Coopers Pale Ale")
    }

    @Test func keepsNumbersThatArePartOfTheName() {
        #expect(DisplayName.tidy("7 Seed Loaf") == "7 Seed Loaf")
        #expect(DisplayName.tidy("Tropicana 100% Orange") == "Tropicana 100% Orange")
    }

    @Test(arguments: ["Tesco", "500g", "Tesco 500g", "12."])
    func neverTidiesToNothing(name: String) {
        #expect(!DisplayName.tidy(name, brand: "Tesco").isEmpty)
    }
}
