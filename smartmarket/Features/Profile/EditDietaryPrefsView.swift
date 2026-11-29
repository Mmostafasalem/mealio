import SwiftUI

struct EditDietaryPrefsView: View {

    @Bindable var vm: ProfileViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Choose everything that applies. Nourlo won't suggest food that goes against your choices; always check labels for allergens.")
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
            DietPickerList(selected: vm.selectedPreferences, onToggle: { vm.togglePreference($0) },
                           horizontalPadding: 16)
        }
        .padding(.top, 12)
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle("Dietary Preferences")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { vm.save() }
    }
}

#Preview {
    NavigationStack { EditDietaryPrefsView(vm: ProfileViewModel()) }
}
