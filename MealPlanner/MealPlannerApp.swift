//
//  MealPlannerApp.swift
//  MealPlanner
//
//  Created by KazumasaYoshida on 2026/08/16.
//

import SwiftUI

struct ViewControllerRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ViewController {
        ViewController()
    }

    func updateUIViewController(_ uiViewController: ViewController, context: Context) {}
}

@main
struct MealPlannerApp: App {
    var body: some Scene {
        WindowGroup {
            ViewControllerRepresentable()
                .ignoresSafeArea()
        }
    }
}
