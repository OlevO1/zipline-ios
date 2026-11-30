import ZiplineKit

extension Role {
    var title: String {
        switch self {
        case .user: "User"
        case .admin: "Admin"
        case .superadmin: "Super Admin"
        }
    }

    /// What this role can assign (the server's `interactableRoles` rule, `src/lib/role.ts`).
    var assignableRoles: [Role] {
        switch self {
        case .superadmin: [.user, .admin]
        case .admin: [.user]
        case .user: []
        }
    }
}
