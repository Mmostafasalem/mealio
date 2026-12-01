import SwiftUI

struct EditDietaryPrefsView: View {

    @Bindable var vm: ProfileViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Choose everything that applies. Nourlo won't suggest food that goes against your choices; always check labels for allergens.")
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.lg)
            DietPickerList(selected: vm.selectedPreferences, onToggle: { vm.togglePreference($0) },
                           horizontalPadding: Spacing.lg)
        }
        .padding(.top, Spacing.md)
        .background { GrainyGradient().ignoresSafeArea() }
        .navigationTitle("Dietary preferences")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { vm.save() }
    }
}

#Preview {
    NavigationStack { EditDietaryPrefsView(vm: ProfileViewModel()) }
}
