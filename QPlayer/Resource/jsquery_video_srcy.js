//
//  jsquery_video_srcy.js
//
//  Created by Tenfay on 2025/11/25.
//  Copyright © 2023 Tenfay. All rights reserved.
//

(function () {
    const videoSources = new Set();
    const videoExtension = /\.(?:mp4|webm|ogg|ogv|mov|avi|wmv|flv|mkv|m4v|3gp|mpeg|mpg|ts|m3u8)$/i;

    function addVideoSource(value, baseURL) {
        if (typeof value !== 'string' || !value.trim()) return;

        let url;
        try {
            url = new URL(value, baseURL);
        } catch (error) {
            return;
        }

        if ((url.protocol === 'https:' || url.protocol === 'http:') && videoExtension.test(url.pathname)) {
            videoSources.add(url.href);
        }
    }

    function scanDocument(doc) {
        const addSource = value => addVideoSource(value, doc.baseURI);
        doc.querySelectorAll('video').forEach(video => {
            addSource(video.currentSrc);
            addSource(video.src);
            video.querySelectorAll('source').forEach(source => addSource(source.src));
            Object.values(video.dataset || {}).forEach(addSource);
        });

        doc.querySelectorAll('div[data-video], div[class*="video"]').forEach(element => {
            addSource(element.getAttribute('data-src'));
            addSource(element.getAttribute('data-video'));
            addSource(element.getAttribute('data-url'));
        });

        doc.querySelectorAll('link[rel="preload"], link[as="video"]').forEach(link => addSource(link.href));
        doc.querySelectorAll('object, embed').forEach(element => {
            addSource(element.src || element.data);
        });

        const absoluteURL = /(?:^|["'\x60\s(])((?:https?:)?\/\/[^"'\x60\\\s<>]+)/gi;
        const jsonSource = /"src"\s*:\s*("(?:\\.|[^"\\])*")/g;
        doc.querySelectorAll('script').forEach(script => {
            const content = script.textContent || '';
            absoluteURL.lastIndex = 0;
            let match;
            while ((match = absoluteURL.exec(content)) !== null) {
                addSource(match[1]);
            }
            jsonSource.lastIndex = 0;
            while ((match = jsonSource.exec(content)) !== null) {
                try {
                    addSource(JSON.parse(match[1]), doc.baseURI);
                } catch (error) {
                    // A script can contain a string literal that is not valid JSON.
                }
            }
        });

        doc.querySelectorAll('iframe').forEach(iframe => {
            addSource(iframe.src);
            let frameDocument;
            try {
                frameDocument = iframe.contentDocument;
            } catch (error) {
                return;
            }
            if (frameDocument) {
                scanDocument(frameDocument);
            }
        });
    }

    scanDocument(document);
    return { urls: Array.from(videoSources), userAgent: navigator.userAgent };
})();
