//
//  HttpClientApi.swift
//
//  Created by Evan Snyder on 7/17/18.
//

import Foundation

//HTTP Methods
public enum HttpMethod : String, Sendable {
    case  GET
    case  POST
    case  DELETE
    case  PUT
    case  PATCH
}
private let fileName = "HttpClientApi.swift"


open class HttpClientApi: NSObject, @unchecked Sendable{
    //TODO: remove app transport security arbitary constant from info.plist file once we get API"s

    // Shared and never invalidated for the process lifetime — a session created fresh per call
    // and stored only on a throwaway HttpClientApi instance has nothing keeping it retained once
    // makeAPICall returns, which is fragile exactly when a caller (e.g. notification tracking)
    // doesn't hold onto the instance itself.
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration)
    }()

    public static func instance() ->  HttpClientApi{
        
        return HttpClientApi()
    }
    
    func makeAPICall(url: String, params: Params?,
                     method: HttpMethod,
                     success: @escaping @Sendable ( Data?, HTTPURLResponse?, Error? ) -> Void,
                     failure: @escaping @Sendable ( Data?, HTTPURLResponse?, Error? ) -> Void) {
        
        
        guard let requestURL = URL(string: url) else {
            NSLog("invalid URL: \(url)")
            return
        }
        print("makeAPICall for url: " + url)

        var request = URLRequest(url: requestURL)
        let paramsPayload = params?.paramsData

        request.setValue(KeyValueStore.nudgeLibraryVersion,forHTTPHeaderField: KeyValueStore.nudgeLibraryVersionHeader)
        if let params = paramsPayload {
            let  jsonData = try? JSONSerialization.data(withJSONObject: params, options: .prettyPrinted)
            request.setValue(KeyValueStore.applicationJson, forHTTPHeaderField: KeyValueStore.contentType)
            request.httpBody = jsonData

        }
        request.httpMethod = method.rawValue

        HttpClientApi.sharedSession.dataTask(with: request) { (data, response, error) -> Void in
            
            if let data = data {
                
                if let response = response as? HTTPURLResponse, 200...299 ~= response.statusCode {
                    success(data, response, error as NSError?)
                } else {
                    failure(data , response as? HTTPURLResponse, error as NSError?)
                }
            }else {
                failure(data , response as? HTTPURLResponse, error as NSError?)
            }
            }.resume()
    }
}


extension HTTPURLResponse: @unchecked Sendable {}
