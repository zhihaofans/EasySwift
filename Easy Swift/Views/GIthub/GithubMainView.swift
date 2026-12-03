//
//  Github.MainView.swift
//  Easy Swift
//
//  Created by zzh on 2025/1/14.
//

import SwiftUI
import SwiftUtils

#if os(macOS) // 仅 macOS 需要 AppKit 打开外部链接
import AppKit
#endif

struct GithubMainView: View {
    @State private var showingSetting = false

    var body: some View {
        TabView {
            GithubTrendingView()
                .tabItem {
                    Label("探索", systemImage: "flame")
                }
            GithubStarsView()
                .tabItem {
                    Label("收藏", systemImage: "star.fill")
                }
            GithubMyView(showingSetting: $showingSetting)
                .tabItem {
                    Label("我的", systemImage: "person.fill")
                }
        }
        .setNavigationTitle("Github")
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showingSetting = true
                } label: {
                    Image(systemName: "gear")
                }
            }
            #else
            ToolbarItem(placement: .automatic) {
                Button {
                    showingSetting = true
                } label: {
                    Image(systemName: "gear")
                }
            }
            #endif
        }
        // 设置页用 sheet 呈现，避免 push/pop 影响 detail 导航状态与 TabView 选中
        .sheet(isPresented: $showingSetting) {
            GithubSettingView()
        }
    }
}

enum DateType: String, CaseIterable, Identifiable {
    case day, week, month
    var id: Self {
        self
    }

    /// 起始日期（用于 created:> 过滤：今日=1天前、本周=7天前、本月=30天前）
    var sinceDateString: String {
        let daysAgo: Int
        switch self {
        case .day: daysAgo=1
        case .week: daysAgo=7
        case .month: daysAgo=30
        }
        // GitHub 的 created:> 按 UTC 日期比较；用设备时区算会在跨时区时差一天
        var calendar=Calendar(identifier: .gregorian)
        calendar.timeZone=TimeZone(secondsFromGMT: 0) ?? .current
        let date=calendar.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        let formatter=DateFormatter()
        formatter.calendar=calendar
        formatter.locale=Locale(identifier: "en_US_POSIX")
        formatter.timeZone=calendar.timeZone
        formatter.dateFormat="yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

enum LanguageType: String, CaseIterable, Identifiable {
    case swift, java, python, go, javascript
    var id: Self {
        self
    }
}

// Github Trending
struct GithubTrendingView: View {
    /// 点卡片打开的详情（sheet 挂在卡片上，避免与顶层的设置 sheet 冲突）
    @State private var repoDetail: GithubTrendingItem?
    @State private var trendingList: [GithubTrendingItem] = []
    @State private var selectedDate: DateType = .day
    @State private var selectedLanguage: LanguageType = .swift
    @State private var isShowingSafari = false
    @State private var safariUrlString: String = "https://www.apple.com"
    @State private var isLoadingError = false
    @State private var isLoading = true
    @State private var errorText = "加载失败，请重试"
    var body: some View {
        VStack(spacing: 0) {
            // 筛选：时间 + 语言
            VStack(spacing: 12) {
                Picker(selection: $selectedDate) {
                    Text("今日").tag(DateType.day)
                    Text("本周").tag(DateType.week)
                    Text("本月").tag(DateType.month)
                } label: {
                    Text("时间")
                }
                .onChange(of: selectedDate) { _, _ in
                    self.loadingTrendingData()
                }
                #if os(iOS)
                .pickerStyle(.segmented)
                #else
                .pickerStyle(.menu)
                #endif

                Picker(selection: $selectedLanguage) {
                    Text("Swift").tag(LanguageType.swift)
                    Text("Java").tag(LanguageType.java)
                    Text("Python").tag(LanguageType.python)
                    Text("Go").tag(LanguageType.go)
                    Text("JavaScript").tag(LanguageType.javascript)
                } label: {
                    Text("语言")
                }
                .onChange(of: selectedLanguage) { _, _ in
                    self.loadingTrendingData()
                }
                #if os(iOS)
                .pickerStyle(.navigationLink)
                #else
                .pickerStyle(.menu)
                #endif
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            // 结果列表：官方 trending 卡片式（macOS 网格一行多个，iOS 单列）
            ScrollView {
                #if os(macOS)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                    if isLoadingError {
                        Text("错误:\(errorText)")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    } else if isLoading {
                        ForEach(0..<4, id: \.self) { _ in
                            GithubRepoCardSkeleton()
                        }
                    } else if trendingList.isEmpty {
                        ContentUnavailableView("没有内容", systemImage: "tray")
                    } else {
                        ForEach(trendingList, id: \.id) { item in
                            GithubRepoCardView(item: item)
                                .onClick {
                                    repoDetail=item
                                }
                                .sheet(item: $repoDetail) { repo in
                                    GithubRepoDetailView(item: repo)
                                }
                        }
                    }
                }
                .padding()
                #else
                LazyVStack(spacing: 12) {
                    if isLoadingError {
                        Text("错误:\(errorText)")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    } else if isLoading {
                        ForEach(0..<4, id: \.self) { _ in
                            GithubRepoCardSkeleton()
                        }
                    } else if trendingList.isEmpty {
                        ContentUnavailableView("没有内容", systemImage: "tray")
                    } else {
                        ForEach(trendingList, id: \.id) { item in
                            GithubRepoCardView(item: item)
                                .onClick {
                                    repoDetail=item
                                }
                                .sheet(item: $repoDetail) { repo in
                                    GithubRepoDetailView(item: repo)
                                }
                                .padding(.horizontal)
                        }
                    }
                }
                .padding(.vertical, 8)
                #endif
            }
        }
        .onAppear {
            self.loadingTrendingData()
        }
        .setNavigationTitle("Github")
        // 仅在 iOS 上挂载 Safari 预览修饰符，macOS 移除避免链接错误
        #if os(iOS)
        .showSafariWebPreviewView(safariUrlString, isPresented: $isShowingSafari)
        #endif
    }

    private func loadingTrendingData() {
        isLoadingError=false
        isLoading=true
        trendingList.removeAll()
        GithubTrendingService().getTrendingList(language: selectedLanguage.rawValue, sinceDate: selectedDate.sinceDateString) { result in
            trendingList = result.items
            isLoading=false
        } fail: { err in
            debugPrint(err)
            errorText = err
            isLoadingError = true
            isLoading=false
        }
    }
}

/// 加载中的骨架卡片：**复用真实卡片**再 `redacted`，
/// 这样 padding、玻璃材质、字号、行数都和加载完成后完全一致（另写一套会看起来"两个样式"）
struct GithubRepoCardSkeleton: View {
    var body: some View {
        GithubRepoCardView(item: .skeleton)
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityLabel("正在加载仓库列表")
    }
}

// Github 仓库卡片（参考官方 trending 卡片式）
struct GithubRepoCardView: View {
    let item: GithubTrendingItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 标题：仓库图标 + owner/name
            HStack(spacing: 6) {
                Image(systemName: "book.closed")
                    .foregroundStyle(.secondary)
                Text(item.full_name)
                    .font(.headline)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
            }
            // 描述
            if let desc=item.description, desc.isNotEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            // 底部信息：语言色点 + 语言名 / star / fork
            HStack(spacing: 16) {
                if let lang=item.language, lang.isNotEmpty {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(languageColor(lang))
                            .frame(width: 10, height: 10)
                        Text(lang)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Label("\(item.stargazers_count)", systemImage: "star")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Label("\(item.forks_count)", systemImage: "tuningfork")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 12))
    }

    // 语言对应色点颜色（参考 GitHub 官方语言色）
    private func languageColor(_ lang: String) -> Color {
        switch lang.lowercased() {
        case "swift": return .orange
        case "python": return .blue
        case "java": return .red
        case "go": return .cyan
        case "javascript": return .yellow
        case "typescript": return .blue
        case "rust": return .orange
        case "kotlin": return .purple
        case "c++", "c#", "c": return .pink
        default: return .gray
        }
    }
}

// Github Stars / Watch / Fork

enum StarsViewType: String, CaseIterable, Identifiable {
    case star, watch, fork
    var id: Self {
        self
    }
}

struct GithubStarsView: View {
    @State private var repoDetail: GithubTrendingItem?
    @State private var resultList: [GithubTrendingItem] = []
    @State private var selectedType: StarsViewType = .star
    @State private var isShowingSafari = false
    @State private var safariUrlString: String = "https://www.apple.com"
    @State private var isLoadingError = false
    @State private var isLoading = true
    @State private var errorText = "加载失败，请重试"
    @AppStorage("github_username") var UserName: String = ""
    var body: some View {
        VStack {
            if UserName.isNotEmpty {
                ScrollView {
                    #if os(macOS)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                        if isLoadingError {
                            Text("错误:\(errorText)")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        } else if isLoading {
                            ForEach(0..<6, id: \.self) { _ in
                                GithubRepoCardSkeleton()
                            }
                        } else if resultList.isEmpty {
                            ContentUnavailableView("没有内容", systemImage: "tray")
                        } else {
                            ForEach(resultList, id: \.id) { item in
                                GithubRepoCardView(item: item)
                                    .onClick {
                                        repoDetail=item
                                    }
                                    .sheet(item: $repoDetail) { repo in
                                        GithubRepoDetailView(item: repo)
                                    }
                            }
                        }
                    }
                    .padding()
                    #else
                    LazyVStack(spacing: 12) {
                        if isLoadingError {
                            Text("错误:\(errorText)")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        } else if isLoading {
                            ForEach(0..<6, id: \.self) { _ in
                                GithubRepoCardSkeleton()
                            }
                        } else if resultList.isEmpty {
                            ContentUnavailableView("没有内容", systemImage: "tray")
                        } else {
                            ForEach(resultList, id: \.id) { item in
                                GithubRepoCardView(item: item)
                                    .onClick {
                                        repoDetail=item
                                    }
                                    .sheet(item: $repoDetail) { repo in
                                        GithubRepoDetailView(item: repo)
                                    }
                                    .padding(.horizontal)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                    #endif
                }
                #if os(iOS)
                .showSafariWebPreviewView(safariUrlString, isPresented: $isShowingSafari)
                #endif
            } else {
                Spacer()
                Text("请先登录").font(.largeTitle)
                Spacer()
            }
        }.onAppear {
            if UserName.isNotEmpty {
                self.loadingData()
            }
        }
        .setNavigationTitle(UserName.isEmpty ? "Github Stars" : "\(UserName) 's Stars")
    }

    private func loadingData() {
        isLoadingError=false
        isLoading=true
        resultList.removeAll()
        GithubUserService().getStarsList { result in
            resultList = result
            isLoading=false
        } fail: { err in
            debugPrint(err)
            errorText = err.message
            isLoadingError = true
            isLoading=false
        }
    }
}

#Preview {
    GithubMainView()
}
