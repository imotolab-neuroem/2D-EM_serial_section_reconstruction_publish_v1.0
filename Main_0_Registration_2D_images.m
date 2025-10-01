% Initialize
[inputFile, inputPath] = uigetfile({'*.jpg';'*.tif'}, 'Select image files', 'MultiSelect', 'on');
if ~iscell(inputFile)
    inputFile = {inputFile};  % Make sure inputFile is a cell array even if only one file is selected
end

% Sort image files based on the number at the end of the filename
numbers = cell2mat(arrayfun(@(x) firstFromScan(inputFile{x}), 1:length(inputFile), 'UniformOutput', false));
[~, idx] = sort(numbers);
inputFile = inputFile(idx);

% Initialize the cell array to store the polygons
polygons = cell(size(inputFile));

% Initialize the current image index
imgIndex = 1;

% Create figure and subplots
figHandle = figure;
imgAx = subplot(1,3,1);   % subplot for all images with slider
baseImage = imread(fullfile(inputPath, inputFile{1}));
hImg = imshow(baseImage, 'Parent', imgAx);
numImages = numel(inputFile);
uicontrol('Style', 'slider', 'Min', 1, 'Max', numImages, 'Value', 1,...
    'Position', [20 20 200 20], 'SliderStep', [1/(numImages-1) 1/(numImages-1)], ...
    'Callback', @(src,~) updateImg(src, hImg, figHandle));

% Create output directory
outputPath = fullfile(inputPath, 'registeredImages');
if ~exist(outputPath, 'dir')
    mkdir(outputPath);
end

% Initialize registered image cell array
registeredImages = cell(size(inputFile));
baseImage = imread(fullfile(inputPath, inputFile{1}));

% Save the base (first) image 
[~, baseImageName, baseImageExt] = fileparts(inputFile{1});
baseImageFile = fullfile(outputPath, [baseImageName '_registered' baseImageExt]);
imwrite(baseImage, baseImageFile);

% The first image is the base image
registeredImages{1} = baseImage;

% Save the registeredImages, inputPath, and inputFile in the figure's application data
setappdata(figHandle, 'registeredImages', registeredImages);
setappdata(figHandle, 'inputPath', inputPath);
setappdata(figHandle, 'inputFile', inputFile);

% Initialize a reference image axis
refImgAx = subplot(1,3,2);   % subplot for reference image
imshow(baseImage, 'Parent', refImgAx); title(strrep(inputFile{1}, '_', '__'), 'Parent', refImgAx);

% Initialize a target image axis
targetImgAx = subplot(1,3,3);   % subplot for target image
nextImage = imread(fullfile(inputPath, inputFile{2}));
imshow(nextImage, 'Parent', targetImgAx); title(strrep(inputFile{2}, '_', '__'), 'Parent', targetImgAx);

% Main loop
while true
    % User interaction to draw the polygon on reference image
    h1 = drawpolygon('Parent', refImgAx, 'LineWidth', 1.5, 'Color', 'g');
    hText1 = showNumber(refImgAx, h1.Position);


    % Store the polygon vertices in the cell array
    polygons{imgIndex} = h1.Position;  % Save the polygon vertices before h1 is deleted

    if imgIndex < numel(inputFile)
        % Drawing polygon on the new image in subplot 3 (target image)
        h2 = drawpolygon('Parent', targetImgAx, 'LineWidth', 1.5, 'Color', 'g');
        hText2 = showNumber(targetImgAx, h2.Position);

        % Store the polygon vertices in the cell array
        polygons{imgIndex+1} = h2.Position;  % Save the polygon vertices before h2 is deleted

        basePolygon = polygons{imgIndex};
        if size(polygons{imgIndex+1},1) ~= size(basePolygon,1)
            fprintf('Number of vertices in polygons should be same.\n');
            
            % Clear the polygons and allow re-drawing
            delete(h1);
            delete(h2);
            delete(hText1);
            delete(hText2);
            continue;  % Skip the remaining part of the loop
        else
            img = imread(fullfile(inputPath, inputFile{imgIndex+1}));

            % Using registrationFunction to compute the affine transformation matrix
            [tform, flag] = registrationFunction(polygons{imgIndex+1}, basePolygon); 
            
            if flag  % If RANSAC failed
                fprintf('RANSAC failed. Please draw keypoints again.\n');
                delete(h1);  % Delete the previous polygon in plot2
                delete(h2);  % Delete the previous polygon in plot3
                delete(hText1);
                delete(hText2);
                continue  % Skip the remaining part of the loop
            end

            registeredImage = imwarp(img, tform, 'OutputView', imref2d(size(baseImage)));
            registeredImages{imgIndex+1} = registeredImage; % Save registered image to cell array
            fprintf('Image %s and %s are registered.\n', inputFile{imgIndex}, inputFile{imgIndex+1});

            % Save the registered image
            [~, imageName, imageExt] = fileparts(inputFile{imgIndex+1});
            outputPath = fullfile(inputPath, 'registeredImages');
            if ~exist(outputPath, 'dir')
                mkdir(outputPath);
            end
            outputImageFile = fullfile(outputPath, [imageName '_registered' imageExt]);
            imwrite(registeredImage, outputImageFile);

            % Save the updated registeredImages in the figure's application data
            setappdata(figHandle, 'registeredImages', registeredImages);
        end
    end

    % Ask user if they want to move to the next section
    response = input('Go to next section (y/n)? ', 's');
    if strcmp(response, 'n')
        % Clear the polygon and allow re-drawing
        delete(h1);
        delete(h2);
        delete(hText1);
        delete(hText2);
    elseif strcmp(response, 'y')
        % Move to the next image
        imgIndex = imgIndex + 1;
        if imgIndex >= numel(inputFile)
            fprintf('No more images, exiting the loop.\n');
            break;
        end
        % Update the reference image in subplot 2
        delete(h1);
        delete(h2);
        delete(hText1);
        delete(hText2);
        cla(refImgAx);
        imshow(registeredImages{imgIndex}, 'Parent', refImgAx); title(strrep(inputFile{imgIndex}, '_', '__'), 'Parent', refImgAx);
        drawnow;  % Force MATLAB to update the figure window

        % After user confirms moving to the next image, load the next image to plot3 if it exists.
        if imgIndex+1 <= numel(inputFile)
            nextImage = imread(fullfile(inputPath, inputFile{imgIndex+1}));
            cla(targetImgAx);
            imshow(nextImage, 'Parent', targetImgAx); title(strrep(inputFile{imgIndex+1}, '_', '__'), 'Parent', targetImgAx);
        end
    end
end



% Function to scan and return the first number from the file name
function num = firstFromScan(filename)
    nums = sscanf(filename, '%*[^_]_%d');
    if ~isempty(nums)
        num = nums(1);
    else
        num = NaN;
    end
end

% Update image function
function updateImg(slider, hImg, figHandle)
    idx = round(slider.Value);
    registeredImages = getappdata(figHandle, 'registeredImages');
    inputPath = getappdata(figHandle, 'inputPath');
    inputFile = getappdata(figHandle, 'inputFile');
    
    if idx <= numel(registeredImages) && ~isempty(registeredImages{idx})
        hImg.CData = registeredImages{idx};
    else
        hImg.CData = imread(fullfile(inputPath, inputFile{idx}));
    end
end

% Function to show number near the keypoints
function hText = showNumber(axHandle, positions)
    hText = gobjects(size(positions, 1), 1);  % Initialize graphics object array
    xOffset = diff(axHandle.XLim) * 0.02;  % Offset to move labels away from keypoints
    yOffset = diff(axHandle.YLim) * 0.02;  % Offset to move labels away from keypoints
    for i = 1:size(positions, 1)
        hText(i) = text(axHandle, positions(i, 1)+xOffset, positions(i, 2)+yOffset, num2str(i), ...
                        'BackgroundColor', 'black', 'Color', 'white', 'FontSize', 8, ...
                        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
    end
end
